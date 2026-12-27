// Firma y difunde una llamada a qusd-v2 (o a QUSD v1) desde la línea de comandos.
//
//   STX_PRIVATE_KEY=<hex> node scripts/call.mjs <function> [args...] [--v1] [--testnet] [--dry] [--wait] [--fee=<uSTX>] [--contract=<SP…>]
//   node scripts/call.mjs <read-only-function> [args...] --read [--v1] [--testnet] [--contract=<SP…>]
//
// Argumentos por prefijo:  u123 → uint · SP…/ST… → principal · none → (optional none)
//                          "texto" → string-ascii · utf8:"…" → string-utf8 · 0x… → buff (opcional some)
// Ejemplos:
//   node scripts/call.mjs set-minter SP2HOTKEY…
//   node scripts/call.mjs block-principal SP3BAD… "OFAC-2026-001"
//   node scripts/call.mjs mint-memo u100000000 SP2HOTKEY… 0x6d6967726174696f6e
//   node scripts/call.mjs burn u95150855000000 SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2 --v1
//   node scripts/call.mjs get-owner --read
// --dry      construye y muestra la transacción sin difundirla (no consulta nonce ni saldo).
// --wait     tras difundir, espera a que la transacción se confirme; sale con código 3 si aborta.
//            Úsalo siempre: las llamadas firmadas por la misma llave deben ir en serie.
// --read     llama una función read-only; no necesita llave.
// La llave también puede venir de la frase semilla: STX_MNEMONIC (y STX_ACCOUNT), ver scripts/key.mjs.
// --contract dirección que publicó el contrato, para ensayos desplegados desde otra llave.

import { signerKey } from './key.mjs'
import { makeContractCall, broadcastTransaction, fetchCallReadOnlyFunction, cvToString, Cl, AnchorMode, PostConditionMode, getAddressFromPrivateKey } from '@stacks/transactions'

const argv = process.argv.slice(2)
const flags = Object.fromEntries(argv.filter(a => a.startsWith('--')).map(a => { const [k, v] = a.slice(2).split('='); return [k, v ?? true] }))
const [fn, ...rawArgs] = argv.filter(a => !a.startsWith('--'))
if (!fn) { console.error('uso: node scripts/call.mjs <function> [args...] [--v1] [--testnet] [--dry] [--wait] [--read] [--fee=uSTX] [--contract=SP…]'); process.exit(1) }

const network = flags.testnet ? 'testnet' : 'mainnet'
const api = flags.testnet ? 'https://api.testnet.hiro.so' : 'https://api.hiro.so'
const contractAddress = flags.contract || (flags.testnet ? 'ST14CTSJZNKZ7YTR6C84368J2QXRW8RC20K8V67HB' : 'SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2')
const contractName = flags.v1 ? 'QUSD' : 'qusd-v2'

const parse = (a) => {
	if (a === 'none') return Cl.none()
	if (/^u\d+$/.test(a)) return Cl.uint(a.slice(1))
	if (/^S[PT][0-9A-Z]{28,41}(\.[a-z0-9-]+)?$/.test(a)) return Cl.principal(a)
	if (/^0x[0-9a-fA-F]*$/.test(a)) return Cl.some(Cl.bufferFromHex(a.slice(2)))
	if (a.startsWith('utf8:')) return Cl.stringUtf8(a.slice(5).replace(/^"|"$/g, ''))
	return Cl.stringAscii(a.replace(/^"|"$/g, ''))
}
const functionArgs = rawArgs.map(parse)

if (flags.read) {
	const result = await fetchCallReadOnlyFunction({ contractAddress, contractName, functionName: fn, functionArgs, senderAddress: contractAddress, network })
	console.log(`${network} · ${contractAddress}.${contractName}::${fn}(${rawArgs.join(', ')}) → ${cvToString(result)}`)
	process.exit(0)
}

const senderKey = signerKey()
const sender = getAddressFromPrivateKey(senderKey, network)

const opts = {
	contractAddress, contractName, functionName: fn, functionArgs,
	senderKey, network, anchorMode: AnchorMode.Any,
	// Las llamadas de tesorería mueven el token del propio contrato: sin post-conditions estrictas
	// una transferencia/quema fallaría por `abort_by_post_condition` (pasó en 2025 con v1).
	postConditionMode: PostConditionMode.Allow,
}
if (flags.fee) opts.fee = BigInt(flags.fee)
if (flags.dry) { opts.nonce = 0n; opts.fee = opts.fee ?? 1000n }

const tx = await makeContractCall(opts)
console.log(`${network} · ${contractAddress}.${contractName}::${fn}(${rawArgs.join(', ')}) · sender ${sender}`)
if (flags.dry) { console.log(`dry-run · ${tx.serialize().length} bytes · txid ${tx.txid()}`); process.exit(0) }

const res = await broadcastTransaction({ transaction: tx, network })
if (res.error) { console.error('rechazada:', res.error, res.reason || '', res.reason_data ? JSON.stringify(res.reason_data) : ''); process.exit(2) }
console.log(`difundida · txid ${res.txid}`)
console.log(`https://explorer.hiro.so/txid/${res.txid}${flags.testnet ? '?chain=testnet' : ''}`)

if (flags.wait) {
	// El API devuelve 404 unos segundos hasta que el nodo indexa la transacción.
	for (;;) {
		await new Promise(r => setTimeout(r, 5000))
		const info = await fetch(`${api}/extended/v1/tx/0x${res.txid.replace(/^0x/, '')}`).then(r => r.ok ? r.json() : null).catch(() => null)
		if (!info || info.tx_status === 'pending') { process.stdout.write('.'); continue }
		console.log(`\n${info.tx_status} · bloque ${info.block_height} · ${info.tx_result?.repr}`)
		process.exit(info.tx_status === 'success' ? 0 : 3)
	}
}
