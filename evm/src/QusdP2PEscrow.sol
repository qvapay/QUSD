// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

import {IERC20} from "@openzeppelin-contracts/token/ERC20/IERC20.sol";
import {IERC20Permit} from "@openzeppelin-contracts/token/ERC20/extensions/IERC20Permit.sol";
import {SafeERC20} from "@openzeppelin-contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable, Ownable2Step} from "@openzeppelin-contracts/access/Ownable2Step.sol";
import {Context} from "@openzeppelin-contracts/utils/Context.sol";
import {ERC2771Context} from "@openzeppelin-contracts/metatx/ERC2771Context.sol";
import {ReentrancyGuard} from "@openzeppelin-contracts/utils/ReentrancyGuard.sol";

/// @dev The part of QUSD the escrow reads so its compliance rules follow the token's roles.
interface IQusdCompliance {
    function isBlocked(address account) external view returns (bool);
    function complianceOfficer() external view returns (address);
    function owner() external view returns (address);
    function blockedPropertyAccount() external view returns (address);
}

/// @title QUSD P2P escrow
/// @notice Holds the seller's QUSD while the buyer pays in fiat off-chain.
///
///   open      seller locks QUSD, for one buyer or for anyone
///   take      a buyer takes an open offer; the payment window starts
///   markPaid  buyer declares the fiat payment; from here the seller can no longer cancel
///   release   seller sends the QUSD to the buyer
///   cancel    seller: before a buyer takes it, or after the window expires unpaid.
///             buyer: any time, back to the seller
///   dispute   either party, once paid. Only then can the arbiter act
///   resolve   arbiter sends a disputed trade to the buyer or back to the seller, nowhere else
///   seizeTrade  QUSD's compliance officer moves one trade to the blocked-property account
///
/// No payout leaves while the seller or the buyer is on QUSD's blocklist. Every call can be
/// sponsored: users sign, a relayer pays the gas through the ERC-2771 forwarder.
contract QusdP2PEscrow is ERC2771Context, Ownable2Step, ReentrancyGuard {
    using SafeERC20 for IERC20;

    enum State {
        None,
        Open, // locked, waiting for a buyer
        Taken, // buyer set, payment window running
        Paid, // buyer declared the payment
        Disputed,
        Released,
        Cancelled,
        Resolved,
        Seized
    }

    struct Trade {
        address seller;
        uint64 payWindow; // seconds the buyer has to pay once the trade is taken
        State state;
        address buyer;
        uint64 payDeadline;
        uint16 feeBps; // fee in force when the trade was opened
        uint256 amount;
        bytes32 terms; // hash of the off-chain offer terms, evidence in a dispute
    }

    uint16 public constant MAX_FEE_BPS = 100; // 1%
    uint64 public constant MIN_PAY_WINDOW = 10 minutes;
    uint64 public constant MAX_PAY_WINDOW = 7 days;

    IERC20 public immutable token;

    address public arbiter;
    address public feeRecipient;
    uint16 public feeBps;
    uint256 public maxTradeAmount;
    bool public closed; // no new trades; open ones still settle

    uint256 public lastTradeId;
    uint256 public totalLocked; // QUSD owed to open trades; the balance must never be lower
    mapping(uint256 id => Trade) private _trades;

    event TradeOpened(
        uint256 indexed id,
        address indexed seller,
        address indexed buyer,
        uint256 amount,
        bytes32 terms,
        uint64 payWindow,
        uint16 feeBps
    );
    event TradeTaken(uint256 indexed id, address indexed buyer, uint64 payDeadline);
    event TradePaid(uint256 indexed id, address indexed buyer);
    event TradeReleased(uint256 indexed id, address indexed buyer, uint256 amount, uint256 fee);
    event TradeCancelled(uint256 indexed id, address indexed by, uint256 amount);
    event TradeDisputed(uint256 indexed id, address indexed by);
    event TradeResolved(uint256 indexed id, bool toBuyer, address indexed by, uint256 amount, uint256 fee);
    event TradeSeized(uint256 indexed id, address indexed to, uint256 amount, string orderRef, address indexed by);
    event ArbiterSet(address indexed account);
    event FeeSet(uint16 feeBps, address indexed recipient);
    event MaxTradeAmountSet(uint256 amount);
    event ClosedSet(bool closed);

    error NotParty();
    error WrongState(State state);
    error TooEarly(uint64 payDeadline);
    error InvalidParameters();
    error PartyBlocked(address account);
    error NotBlocked();
    error MarketClosed();
    error RenounceDisabled();

    constructor(IERC20 token_, address forwarder, address initialOwner, address arbiter_, uint256 maxTradeAmount_)
        ERC2771Context(forwarder)
        Ownable(initialOwner)
    {
        if (address(token_) == address(0) || arbiter_ == address(0)) revert InvalidParameters();
        token = token_;
        arbiter = arbiter_;
        feeRecipient = initialOwner;
        maxTradeAmount = maxTradeAmount_;
    }

    function getTrade(uint256 id) external view returns (Trade memory) {
        return _trades[id];
    }

    // ------------------------------------------------------------------------------------
    // Seller locks
    // ------------------------------------------------------------------------------------

    /// @param buyer the counterparty, or address(0) to let anyone take the offer.
    /// @param terms hash of the off-chain offer (currency, rate, payment method).
    /// @param payWindow seconds the buyer has to pay after taking the trade.
    function open(address buyer, uint256 amount, bytes32 terms, uint64 payWindow)
        external
        nonReentrant
        returns (uint256)
    {
        return _open(buyer, amount, terms, payWindow);
    }

    /// @notice `open` with an EIP-2612 signature instead of a prior `approve`, so a seller
    /// with no BNB can lock in a single sponsored transaction.
    function openWithPermit(
        address buyer,
        uint256 amount,
        bytes32 terms,
        uint64 payWindow,
        uint256 permitDeadline,
        uint8 v,
        bytes32 r,
        bytes32 s
    ) external nonReentrant returns (uint256) {
        // If someone already submitted this same permit the call reverts, but the allowance
        // is set, so the lock below still goes through.
        try IERC20Permit(address(token)).permit(_msgSender(), address(this), amount, permitDeadline, v, r, s) {}
            catch {}
        return _open(buyer, amount, terms, payWindow);
    }

    function _open(address buyer, uint256 amount, bytes32 terms, uint64 payWindow) private returns (uint256 id) {
        address seller = _msgSender();
        if (closed) revert MarketClosed();
        if (amount == 0 || amount > maxTradeAmount || buyer == seller) revert InvalidParameters();
        if (payWindow < MIN_PAY_WINDOW || payWindow > MAX_PAY_WINDOW) revert InvalidParameters();
        _requireNotBlocked(seller);

        id = ++lastTradeId;
        Trade storage t = _trades[id];
        t.seller = seller;
        t.amount = amount;
        t.terms = terms;
        t.payWindow = payWindow;
        t.feeBps = feeBps;
        totalLocked += amount;
        // forge-lint: disable-next-line(reentrancy-events) -- the only call before it is a view on the token
        emit TradeOpened(id, seller, buyer, amount, terms, payWindow, t.feeBps);

        if (buyer == address(0)) {
            t.state = State.Open;
        } else {
            _requireNotBlocked(buyer);
            _assignBuyer(id, t, buyer);
        }
        // forge-lint: disable-next-line(arbitrary-send-erc20) -- seller is _msgSender(), the ERC-2771 signer
        token.safeTransferFrom(seller, address(this), amount);
    }

    // ------------------------------------------------------------------------------------
    // Buyer
    // ------------------------------------------------------------------------------------

    function take(uint256 id) external {
        Trade storage t = _trades[id];
        address buyer = _msgSender();
        if (t.state != State.Open) revert WrongState(t.state);
        if (buyer == t.seller) revert InvalidParameters();
        _requireNotBlocked(buyer);
        _assignBuyer(id, t, buyer);
    }

    function markPaid(uint256 id) external {
        Trade storage t = _trades[id];
        if (_msgSender() != t.buyer) revert NotParty();
        if (t.state != State.Taken) revert WrongState(t.state);
        t.state = State.Paid;
        emit TradePaid(id, t.buyer);
    }

    // ------------------------------------------------------------------------------------
    // Settlement
    // ------------------------------------------------------------------------------------

    function release(uint256 id) external nonReentrant {
        Trade storage t = _trades[id];
        if (_msgSender() != t.seller) revert NotParty();
        if (t.state != State.Taken && t.state != State.Paid && t.state != State.Disputed) revert WrongState(t.state);
        t.state = State.Released;
        uint256 fee = _payBuyer(t);
        emit TradeReleased(id, t.buyer, t.amount, fee);
    }

    function cancel(uint256 id) external nonReentrant {
        Trade storage t = _trades[id];
        address sender = _msgSender();
        if (sender == t.seller) {
            if (t.state == State.Taken) {
                // forge-lint: disable-next-line(block-timestamp) -- windows are 10 minutes or longer
                if (block.timestamp < t.payDeadline) revert TooEarly(t.payDeadline);
            } else if (t.state != State.Open) {
                revert WrongState(t.state);
            }
        } else if (sender == t.buyer) {
            if (t.state != State.Taken && t.state != State.Paid && t.state != State.Disputed) {
                revert WrongState(t.state);
            }
        } else {
            revert NotParty();
        }
        t.state = State.Cancelled;
        _paySeller(t);
        emit TradeCancelled(id, sender, t.amount);
    }

    function dispute(uint256 id) external {
        Trade storage t = _trades[id];
        address sender = _msgSender();
        if (sender != t.seller && sender != t.buyer) revert NotParty();
        if (t.state != State.Paid) revert WrongState(t.state);
        t.state = State.Disputed;
        emit TradeDisputed(id, sender);
    }

    function resolve(uint256 id, bool toBuyer) external nonReentrant {
        Trade storage t = _trades[id];
        if (_msgSender() != arbiter) revert NotParty();
        if (t.state != State.Disputed) revert WrongState(t.state);
        t.state = State.Resolved;
        uint256 fee = 0;
        if (toBuyer) fee = _payBuyer(t);
        else _paySeller(t);
        emit TradeResolved(id, toBuyer, arbiter, t.amount, fee);
    }

    // ------------------------------------------------------------------------------------
    // Compliance
    // ------------------------------------------------------------------------------------

    /// @notice Moves the QUSD of one trade to QUSD's blocked-property account. Only QUSD's
    /// compliance officer or owner, and only when the seller or the buyer is blocked.
    /// @dev Use this instead of `QUSD.seize` on the escrow address: that one would leave the
    /// escrow short for the other trades. It needs the token unpaused.
    function seizeTrade(uint256 id, string calldata orderRef) external nonReentrant {
        Trade storage t = _trades[id];
        IQusdCompliance qusd = IQusdCompliance(address(token));
        address sender = _msgSender();
        if (sender != qusd.complianceOfficer() && sender != qusd.owner()) revert NotParty();
        if (t.state != State.Open && t.state != State.Taken && t.state != State.Paid && t.state != State.Disputed) {
            revert WrongState(t.state);
        }
        if (!qusd.isBlocked(t.seller) && !(t.buyer != address(0) && qusd.isBlocked(t.buyer))) revert NotBlocked();
        t.state = State.Seized;
        totalLocked -= t.amount;
        address to = qusd.blockedPropertyAccount();
        token.safeTransfer(to, t.amount);
        emit TradeSeized(id, to, t.amount, orderRef, sender);
    }

    // ------------------------------------------------------------------------------------
    // Admin (owner)
    // ------------------------------------------------------------------------------------

    function setArbiter(address account) external onlyOwner {
        if (account == address(0)) revert InvalidParameters();
        arbiter = account;
        emit ArbiterSet(account);
    }

    /// @notice Applies to trades opened from now on; open trades keep the fee they started with.
    function setFee(uint16 feeBps_, address recipient) external onlyOwner {
        if (feeBps_ > MAX_FEE_BPS || recipient == address(0)) revert InvalidParameters();
        feeBps = feeBps_;
        feeRecipient = recipient;
        emit FeeSet(feeBps_, recipient);
    }

    function setMaxTradeAmount(uint256 amount) external onlyOwner {
        maxTradeAmount = amount;
        emit MaxTradeAmountSet(amount);
    }

    function setClosed(bool closed_) external onlyOwner {
        closed = closed_;
        emit ClosedSet(closed_);
    }

    function renounceOwnership() public pure override {
        revert RenounceDisabled();
    }

    // ------------------------------------------------------------------------------------
    // Internals
    // ------------------------------------------------------------------------------------

    function _assignBuyer(uint256 id, Trade storage t, address buyer) private {
        t.buyer = buyer;
        t.state = State.Taken;
        t.payDeadline = uint64(block.timestamp) + t.payWindow;
        // forge-lint: disable-next-line(reentrancy-events) -- the only call before it is a view on the token
        emit TradeTaken(id, buyer, t.payDeadline);
    }

    function _requireNotBlocked(address account) private view {
        if (IQusdCompliance(address(token)).isBlocked(account)) revert PartyBlocked(account);
    }

    /// @dev The token only looks at the escrow and the recipient, so the escrow checks both
    /// parties itself: a blocked seller must not be able to push funds out to a clean buyer.
    function _requireBothClean(Trade storage t) private view {
        _requireNotBlocked(t.seller);
        if (t.buyer != address(0)) _requireNotBlocked(t.buyer);
    }

    function _payBuyer(Trade storage t) private returns (uint256 fee) {
        _requireBothClean(t);
        totalLocked -= t.amount;
        fee = (t.amount * t.feeBps) / 10_000;
        if (fee != 0) token.safeTransfer(feeRecipient, fee);
        token.safeTransfer(t.buyer, t.amount - fee);
    }

    function _paySeller(Trade storage t) private {
        _requireBothClean(t);
        totalLocked -= t.amount;
        token.safeTransfer(t.seller, t.amount);
    }

    // ERC-2771: the real sender is appended by the trusted forwarder.
    function _msgSender() internal view override(Context, ERC2771Context) returns (address) {
        return ERC2771Context._msgSender();
    }

    function _msgData() internal view override(Context, ERC2771Context) returns (bytes calldata) {
        return ERC2771Context._msgData();
    }

    function _contextSuffixLength() internal view override(Context, ERC2771Context) returns (uint256) {
        return ERC2771Context._contextSuffixLength();
    }
}
