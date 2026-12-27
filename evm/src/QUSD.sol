// SPDX-License-Identifier: ISC
pragma solidity 0.8.28;

import {ERC20Upgradeable} from "@openzeppelin-contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import {
    ERC20PermitUpgradeable
} from "@openzeppelin-contracts-upgradeable/token/ERC20/extensions/ERC20PermitUpgradeable.sol";
import {Ownable2StepUpgradeable} from "@openzeppelin-contracts-upgradeable/access/Ownable2StepUpgradeable.sol";
import {UUPSUpgradeable} from "@openzeppelin-contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";

/// @title QUSD (QvaPayUSD) on BSC
/// @notice ERC-20 with the controls the GENIUS Act (Pub. L. 119-27, Sec. 4(a)(5)-(6)) asks of a
/// payment stablecoin issuer: freeze, seize, burn under a lawful order and prevent transfers.
/// It mirrors `qusd-v2` on Stacks: same four roles, same rules, 8 decimals.
///
///   owner                    cold key. Rotates every role and upgrades the code; two-step
///                            transfer, never renounced.
///   minter                   operational key (treasury bridge). Mints on credited deposits, up
///                            to the allowance the owner set, and burns only from its OWN balance.
///   complianceOfficer        blocklist, seize, burn-by-order, pause. The owner can act too.
///   blockedPropertyAccount   holds seized tokens (31 CFR Sec. 501.603). Can never be blocked.
///
/// A blocked account is frozen in full: it cannot send, receive, act as operator, approve,
/// be approved or burn. Only `seize` and `burnByOrder` move its tokens.
///
/// `permit` (EIP-2612) lets a holder approve with a signature, so a relayer can pay the gas.
///
/// Upgradeable (UUPS): this contract is the logic behind an ERC-1967 proxy, and the proxy's
/// address is the token. Only the owner can point the proxy at new logic. The reason is that
/// the rules an issuer must follow are not final yet; the cost is that the owner key can
/// change everything, so it belongs in a multisig.
///
/// Storage: the OpenZeppelin parents keep their state in ERC-7201 namespaces, so the
/// variables below start at slot 0. A new version may only APPEND variables after them.
contract QUSD is ERC20Upgradeable, ERC20PermitUpgradeable, Ownable2StepUpgradeable, UUPSUpgradeable {
    address public minter;
    address public complianceOfficer;
    address public blockedPropertyAccount;
    bool public paused;

    /// @notice What the minter can still mint. Only the owner raises it, so a stolen minter
    /// key cannot create more unbacked QUSD than this.
    uint256 public mintAllowance;

    /// @dev Timestamp of the block in which the account was blocked; 0 means not blocked.
    mapping(address account => uint64 since) public blockedSince;

    event Mint(address indexed account, uint256 amount, bytes32 memo, address indexed by);
    event Burn(address indexed account, uint256 amount, bytes32 memo, address indexed by);
    event Blocked(address indexed account, string reason, address indexed by);
    event Unblocked(address indexed account, address indexed by);
    event Seized(address indexed account, uint256 amount, address indexed to, string orderRef, address indexed by);
    event BurnedByOrder(address indexed account, uint256 amount, string orderRef, address indexed by);
    event Paused(address indexed by);
    event Unpaused(address indexed by);
    event MinterSet(address indexed account, address indexed by);
    event MintAllowanceSet(uint256 allowance, address indexed by);
    event ComplianceOfficerSet(address indexed account, address indexed by);
    event BlockedPropertyAccountSet(address indexed account, address indexed by);

    error MinterOnly();
    error ComplianceOnly();
    error TokenPaused();
    error AccountBlocked(address account);
    error AccountNotBlocked(address account);
    error InvalidParameters();
    error MintAllowanceExceeded(uint256 requested, uint256 available);
    error RenounceDisabled();

    modifier onlyMinter() {
        if (msg.sender != minter) revert MinterOnly();
        _;
    }

    modifier onlyCompliance() {
        if (msg.sender != complianceOfficer && msg.sender != owner()) revert ComplianceOnly();
        _;
    }

    /// @dev The logic contract itself can never be initialized or used as a token.
    constructor() {
        _disableInitializers();
    }

    /// @notice Runs once, in the transaction that creates the proxy.
    /// @param initialOwner receives every role; it reassigns them after deployment.
    function initialize(address initialOwner) external initializer {
        __ERC20_init("QvaPayUSD", "QUSD");
        __ERC20Permit_init("QvaPayUSD");
        __Ownable_init(initialOwner);
        minter = initialOwner;
        complianceOfficer = initialOwner;
        blockedPropertyAccount = initialOwner;
    }

    function decimals() public pure override returns (uint8) {
        return 8;
    }

    function isBlocked(address account) public view returns (bool) {
        return blockedSince[account] != 0;
    }

    // ------------------------------------------------------------------------------------
    // Issuance (minter)
    // ------------------------------------------------------------------------------------

    function mint(address to, uint256 amount) external {
        mintMemo(to, amount, bytes32(0));
    }

    /// @param memo ledger reference (qusd_ledger id) for row-level reconciliation.
    function mintMemo(address to, uint256 amount, bytes32 memo) public onlyMinter {
        if (amount == 0) revert InvalidParameters();
        uint256 available = mintAllowance;
        if (amount > available) revert MintAllowanceExceeded(amount, available);
        mintAllowance = available - amount;
        _mint(to, amount); // refused while paused or to a blocked recipient, see _update
        emit Mint(to, amount, memo, msg.sender);
    }

    function burn(uint256 amount) external {
        burnMemo(amount, bytes32(0));
    }

    /// @notice The minter burns from its own balance only. Destroying a holder's tokens is
    /// `burnByOrder`. Like on Stacks, a pause does not stop redemption burns; a block on the
    /// minter does, because frozen tokens are only destroyed under an order.
    function burnMemo(uint256 amount, bytes32 memo) public onlyMinter {
        if (amount == 0) revert InvalidParameters();
        if (isBlocked(msg.sender)) revert AccountBlocked(msg.sender);
        super._update(msg.sender, address(0), amount);
        emit Burn(msg.sender, amount, memo, msg.sender);
    }

    // ------------------------------------------------------------------------------------
    // Compliance (compliance officer or owner)
    // ------------------------------------------------------------------------------------

    /// @param reason internal case reference, never the text of the order.
    function blockAccount(address account, string calldata reason) external onlyCompliance {
        if (account == blockedPropertyAccount || account == address(0)) revert InvalidParameters();
        blockedSince[account] = uint64(block.timestamp);
        emit Blocked(account, reason, msg.sender);
    }

    function unblockAccount(address account) external onlyCompliance {
        if (!isBlocked(account)) revert AccountNotBlocked(account);
        delete blockedSince[account];
        emit Unblocked(account, msg.sender);
    }

    /// @notice Moves tokens from a blocked account to the blocked-property account.
    /// Requires a prior block, and keeps working while the token is paused.
    function seize(address account, uint256 amount, string calldata orderRef) external onlyCompliance {
        if (!isBlocked(account)) revert AccountNotBlocked(account);
        if (amount == 0) revert InvalidParameters();
        address to = blockedPropertyAccount;
        super._update(account, to, amount);
        emit Seized(account, amount, to, orderRef, msg.sender);
    }

    /// @notice Burns tokens of a blocked account under a lawful order. Works while paused.
    function burnByOrder(address account, uint256 amount, string calldata orderRef) external onlyCompliance {
        if (!isBlocked(account)) revert AccountNotBlocked(account);
        if (amount == 0) revert InvalidParameters();
        super._update(account, address(0), amount);
        emit BurnedByOrder(account, amount, orderRef, msg.sender);
    }

    function pause() external onlyCompliance {
        paused = true;
        emit Paused(msg.sender);
    }

    function unpause() external onlyCompliance {
        paused = false;
        emit Unpaused(msg.sender);
    }

    // ------------------------------------------------------------------------------------
    // Governance (owner)
    // ------------------------------------------------------------------------------------

    function setMinter(address account) external onlyOwner {
        if (account == address(0)) revert InvalidParameters();
        minter = account;
        emit MinterSet(account, msg.sender);
    }

    /// @notice Sets (does not add to) what the minter can still mint.
    function setMintAllowance(uint256 allowance) external onlyOwner {
        mintAllowance = allowance;
        emit MintAllowanceSet(allowance, msg.sender);
    }

    function setComplianceOfficer(address account) external onlyOwner {
        if (account == address(0)) revert InvalidParameters();
        complianceOfficer = account;
        emit ComplianceOfficerSet(account, msg.sender);
    }

    function setBlockedPropertyAccount(address account) external onlyOwner {
        if (account == address(0)) revert InvalidParameters();
        if (isBlocked(account)) revert AccountBlocked(account);
        blockedPropertyAccount = account;
        emit BlockedPropertyAccountSet(account, msg.sender);
    }

    /// @dev Called by `upgradeToAndCall`. The compliance officer and the minter cannot upgrade.
    function _authorizeUpgrade(address newImplementation) internal override onlyOwner {}

    /// @dev An ownerless token could never rotate a compromised role, nor be upgraded.
    function renounceOwnership() public pure override {
        revert RenounceDisabled();
    }

    // ------------------------------------------------------------------------------------
    // Transfer rules
    // ------------------------------------------------------------------------------------

    /// @dev Every transfer, transferFrom and mint passes through here: refused while paused
    /// or when the caller, the sender or the recipient is blocked. The compliance actions and
    /// the minter's burn call `super._update` directly, so they are not subject to these rules.
    function _update(address from, address to, uint256 value) internal override {
        if (paused) revert TokenPaused();
        if (isBlocked(msg.sender)) revert AccountBlocked(msg.sender);
        if (isBlocked(from)) revert AccountBlocked(from);
        if (isBlocked(to)) revert AccountBlocked(to);
        if (to == address(this)) revert InvalidParameters(); // tokens sent here would be stuck
        super._update(from, to, value);
    }

    /// @dev `approve`, `permit` and the allowance spent by `transferFrom` all end here.
    function _approve(address holder, address spender, uint256 value, bool emitEvent) internal override {
        if (isBlocked(holder)) revert AccountBlocked(holder);
        if (isBlocked(spender)) revert AccountBlocked(spender);
        super._approve(holder, spender, value, emitEvent);
    }
}
