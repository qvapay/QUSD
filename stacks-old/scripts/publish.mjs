// Publica contracts/qusd-v2.clar con el payload SIN versión de Clarity.
//
// Desde Stacks 4.1 (mainnet: bloque Bitcoin 979500, dic 2026) la red rechaza cualquier publish que
// fije una versión (`VersionedSmartContract`) y asigna Clarity 7 a los contratos nuevos. Clarinet
// anterior a 4.2 y @stacks/transactions anterior a 7.8 envían el payload versionado y fallan con
// "versioned smart-contract deploys are not accepted since Stacks 4.1".
//
//   STX_PRIVATE_KEY=<hex> node scripts/publish.mjs [--dry] [--wait] [--fee=<uSTX>] [--force]
//   STX_PRIVATE_KEY=<hex> node scripts/publish.mjs --testnet --trait=<ST…> [--name=<contrato>] [--wait]
//
// La llave también puede venir de la frase semilla: STX_MNEMONIC (y STX_ACCOUNT), ver scripts/key.mjs.
//
// --dry      construye y muestra la transacción sin difundirla (no consulta la red).
// --wait     espera la confirmación; sale con código 3 si la transacción aborta.
// --fee      fee en µSTX; por defecto 10 µSTX por byte de fuente (la tarifa que usaba Clarinet).
// --force    publica aunque la llave tenga transacciones pendientes en el mempool.
// --testnet  publica en testnet; requiere --trait porque el trait SIP-010 de mainnet no existe allí:
//            la dirección que publicó `sip-010-trait-ft-standard` en testnet sustituye a la de mainnet.
// --name     nombre del contrato (por defecto qusd-v2); solo para ensayos.
//
// En mainnet solo firma la llave del deployer. Pausa antes el bridge de TronDealer: comparte nonce
// con esa llave y un publish con más fee reemplazaría un mint o burn pendiente.
// Códigos de salida: 1 uso o comprobación previa, 2 rechazada al difundir, 3 minada pero abortada.

import { makeContractDeploy, broadcastTransaction, getAddressFromPrivateKey, PayloadType } from '@stacks/transactions'
import { readFileSync } from 'node:fs'
import { signerKey } from './key.mjs'

const MAINNET_DEPLOYER = 'SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2'
const MAINNET_TRAIT = 'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE'

const argv = process.argv.slice(2)
const flags = Object.fromEntries(argv.filter(a => a.startsWith('--')).map(a => { const [k, v] = a.slice(2).split('='); return [k, v ?? true] }))
const fail = (message, code = 1) => { console.error(message); process.exit(code) }

const network = flags.testnet ? 'testnet' : 'mainnet'
const api = flags.testnet ? 'https://api.testnet.hiro.so' : 'https://api.hiro.so'
const contractName = flags.name || 'qusd-v2'
if (!flags.testnet && flags.name) fail('--name solo se admite con --testnet')

const senderKey = signerKey()
const sender = getAddressFromPrivateKey(senderKey, network)
if (!flags.testnet && sender !== MAINNET_DEPLOYER) fail(`la llave deriva ${sender}; en mainnet solo publica ${MAINNET_DEPLOYER}${process.env.STX_PRIVATE_KEY ? '' : ' (con frase semilla, prueba otra cuenta: STX_ACCOUNT=1, 2…)'}`)

let codeBody = readFileSync(new URL('../contracts/qusd-v2.clar', import.meta.url), 'utf8')
if (flags.testnet) {
	if (typeof flags.trait !== 'string' || !/^ST[0-9A-Z]{28,41}$/.test(flags.trait)) fail('--testnet requiere --trait=<ST…> (quien publicó sip-010-trait-ft-standard en testnet)')
	codeBody = codeBody.replaceAll(MAINNET_TRAIT, flags.trait)
}
const fee = flags.fee ? BigInt(flags.fee) : BigInt(Buffer.byteLength(codeBody) * 10)
const contractId = `${sender}.${contractName}`

if (!flags.dry) {
	const exists = await fetch(`${api}/v2/contracts/interface/${sender}/${contractName}`)
	if (exists.ok) fail(`${contractId} ya está publicado en ${network}`)
	if (exists.status !== 404) fail(`no se pudo comprobar si ${contractId} existe (HTTP ${exists.status})`)
	const nonces = await fetch(`${api}/extended/v1/address/${sender}/nonces`).then(r => r.ok ? r.json() : null).catch(() => null)
	if (!nonces) fail('no se pudo leer el nonce de la llave')
	if (nonces.detected_mempool_nonces.length && !flags.force) fail(`la llave tiene ${nonces.detected_mempool_nonces.length} transacción(es) pendientes: pausa el bridge y espera, o usa --force`)
}

const tx = await makeContractDeploy({ contractName, codeBody, senderKey, network, fee, ...(flags.dry ? { nonce: 0n } : {}) })
if (tx.payload.payloadType !== PayloadType.SmartContract) fail('el payload lleva versión de Clarity: actualiza @stacks/transactions a 7.8 o superior')

console.log(`${network} · publish ${contractId} · ${Buffer.byteLength(codeBody)} bytes · fee ${fee} µSTX · payload sin versión`)
if (flags.dry) { console.log(`dry-run · ${tx.serialize().length / 2} bytes · txid ${tx.txid()}`); process.exit(0) }

const res = await broadcastTransaction({ transaction: tx, network })
if (res.error) fail(`rechazada: ${res.error} ${res.reason || ''} ${res.reason_data ? JSON.stringify(res.reason_data) : ''}`, 2)
console.log(`difundida · txid ${res.txid}`)
console.log(`https://explorer.hiro.so/txid/${res.txid}${flags.testnet ? '?chain=testnet' : ''}`)

if (flags.wait) {
	for (;;) {
		await new Promise(r => setTimeout(r, 5000))
		const info = await fetch(`${api}/extended/v1/tx/0x${res.txid.replace(/^0x/, '')}`).then(r => r.ok ? r.json() : null).catch(() => null)
		if (!info || info.tx_status === 'pending') { process.stdout.write('.'); continue }
		console.log(`\n${info.tx_status} · bloque ${info.block_height} · ${info.tx_result?.repr}`)
		if (info.tx_status !== 'success') process.exit(3)
		const published = await fetch(`${api}/v2/contracts/interface/${sender}/${contractName}`).then(r => r.ok ? r.json() : null).catch(() => null)
		if (published) console.log(`${contractId} · ${published.clarity_version} · ${published.epoch}`)
		process.exit(0)
	}
}
