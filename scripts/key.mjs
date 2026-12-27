// Llave con la que firman publish.mjs y call.mjs. Se lee del entorno, nunca de un archivo:
//
//   STX_PRIVATE_KEY=<hex>            private key en hex (64 o 66 chars), o bien
//   STX_MNEMONIC="doce o 24 palabras"  frase semilla de la wallet (Leather, Xverse, Clarinet)
//   STX_ACCOUNT=<n>                  cuenta de la wallet cuando se usa la frase; por defecto 0 (la primera)
//
// Con la frase, la llave se deriva en memoria por la ruta de Stacks m/44'/5757'/0'/0/<n> y no se
// imprime ni se guarda. Para no dejarla en el historial de la terminal:
//
//   read -s STX_MNEMONIC && export STX_MNEMONIC

import { HDKey } from '@scure/bip32'
import { mnemonicToSeedSync, validateMnemonic } from '@scure/bip39'
import { wordlist } from '@scure/bip39/wordlists/english.js'

export function signerKey() {
	const fail = (message) => { console.error(message); process.exit(1) }
	if (process.env.STX_PRIVATE_KEY) return process.env.STX_PRIVATE_KEY

	const raw = process.env.STX_MNEMONIC
	if (!raw) fail('falta STX_PRIVATE_KEY (hex, 64 o 66 chars) o STX_MNEMONIC (frase semilla)')
	const mnemonic = raw.trim().toLowerCase().split(/\s+/).join(' ')
	const words = mnemonic.split(' ').length
	if (!validateMnemonic(mnemonic, wordlist)) fail(`STX_MNEMONIC no es una frase válida (${words} palabras leídas): revisa que estén todas, en orden y sin errores`)

	const account = Number(process.env.STX_ACCOUNT ?? 0)
	if (!Number.isInteger(account) || account < 0) fail('STX_ACCOUNT debe ser un entero ≥ 0')
	const { privateKey } = HDKey.fromMasterSeed(mnemonicToSeedSync(mnemonic)).derive(`m/44'/5757'/0'/0/${account}`)
	// El sufijo 01 marca llave pública comprimida, la que usan las direcciones de las wallets.
	return Buffer.from(privateKey).toString('hex') + '01'
}
