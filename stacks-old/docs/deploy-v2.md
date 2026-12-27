# Despliegue de `qusd-v2` en mainnet — paso a paso

Estado de partida (16 sep 2026): v1 `SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.QUSD` con
951.510,65 QUSD en circulación, todo en la wallet deployer salvo 2,10 QUSD en
`SP3GPJR3SSX38HEPCMKCHKTAX4PG5PMA6AV0V5N3Q`. El deployer tiene ~127 STX: sobra para
todo (publicar v2 cuesta ~0,13 STX; cada llamada, milésimas).

Herramientas: `scripts/publish.mjs` (publica el contrato) y `scripts/call.mjs` (firma y difunde las
llamadas de roles, quema y mint), ambos con `@stacks/transactions` y la llave en `STX_PRIVATE_KEY`. Todo lo que firma la
**misma llave del deployer** va en serie: Stacks no tolera dos transacciones con el mismo
nonce en vuelo. Usa siempre `--wait`: el script no vuelve hasta que la transacción se
confirma y sale con código 3 si aborta. Las lecturas se hacen con `--read`.

## Ensayos realizados (16 sep 2026)

| Ensayo | Resultado |
|---|---|
| Simnet sobre copia de mainnet (`remote_data`, altura 9006100) con las direcciones reales de minter, CCO y cuenta bloqueada: pasos 4-8 + simulacros de incidente | 9/9 |
| Testnet con llaves desechables: publicación con Clarinet en la forma del plan de mainnet, pasos 5-8 con `call.mjs --wait` y tres firmantes distintos, llamadas que deben abortar, flujo TronDealer, mint erróneo → block + seize → devolución → burn, pausa | todo como se esperaba |
| `clarinet deployments apply` con un contrato ya publicado en el plan | **falla**: `ContractAlreadyExists` y se detiene antes de los siguientes |

## Ensayo del 20 dic 2026 (Stacks 4.1)

Mainnet y testnet están en la época 4.1 desde diciembre de 2026 (mainnet: bloque Bitcoin 979500). La red
rechaza cualquier publish que fije una versión de Clarity y asigna Clarity 7 a los contratos nuevos, así que
los ensayos de septiembre ya no valen para el paso 4.

| Ensayo | Resultado |
|---|---|
| `clarinet deployments apply` (Clarinet 3.23.2) con `clarity-version: 3` en testnet | **rechazado** al difundir: `versioned smart-contract deploys are not accepted since Stacks 4.1` |
| Fuente original bajo Clarity 7 | no compila: `use of unresolved function 'as-contract'`. Se cambió `(as-contract tx-sender)` por `current-contract` (única diferencia) |
| `npm test` con el contrato en Clarity 7 / época 4.1 | 28/28 |
| `scripts/publish.mjs --testnet` con llave desechable | publicado como `Clarity7` · `Epoch41` en `STKRC2NREYHKM416HEREGRHQ4W64VP2C64SR3803.qusd-v2` |
| 23 llamadas con `call.mjs --wait` y dos firmantes: mint, transfer, roles, block, seize, burn-by-order, pausa, metadata, rotación del owner y las que deben abortar (`u100`, `u103`, `u104`, `u105`, `u106`, `u109`) | todo como se esperaba |

## 0. Decisiones previas (un día antes)

| Llave / cuenta | Dirección | Nota |
|---|---|---|
| `owner` (fría) | **por crear** | hardware wallet (Ledger en Leather o Xverse). Solo rota roles. Necesita ~1 STX para pagar `accept-ownership` y futuras rotaciones |
| `minter` (caliente) | `SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2` | el deployer: TronDealer sigue firmando con esta llave, así que **no** hace falta `set-minter` |
| `compliance-officer` | `SP2J7CQBA1X225FNNQH5JDPXNV9R6J6R5DX5AXHQ9` | firma `block`/`seize`/`burn-by-order`/`pause`. Hoy tiene 0 STX: envíale unos STX antes de necesitarlo en un incidente |
| `blocked-property-account` | `SP1WFBS3FDQ6PW5QHSS951RY20A4YHFVWC1Q5YNB3` | nueva y vacía (nonce 0), solo para propiedad bloqueada (§ 501.603). Solo necesita STX si alguna vez devuelve fondos |

Ten a mano el hex de la llave privada del deployer (`STX_PRIVATE_KEY`). Coordina con qpweb:
durante el paso 7 se congelan depósitos y retiros unos minutos.

## 1. Instalar y comprobar

```bash
cd ~/webs/QUSD && npm install
npm test                # 28/28
brew upgrade clarinet   # opcional: `clarinet check` y la consola necesitan Clarinet 4.3 o superior
```

Clarinet ya no interviene en la publicación. Las versiones 3.x ni siquiera leen el `Clarinet.toml`
actual (`epoch = "4.1"`).

## 2. Credenciales de despliegue

Solo hace falta el hex de la llave privada del deployer en la variable `STX_PRIVATE_KEY` de la terminal
donde se ejecutan los scripts. No se guarda en ningún archivo del repo y ya no se usa
`settings/Mainnet.toml`.

Si solo tienes la frase semilla de la wallet, úsala en `STX_MNEMONIC` en lugar de `STX_PRIVATE_KEY`:
`read -s STX_MNEMONIC && export STX_MNEMONIC`. Los scripts derivan la llave en memoria
(`scripts/key.mjs`). Si la dirección del deployer no es la primera cuenta de la wallet, indica cuál con
`STX_ACCOUNT=1`, `2`…

## 3. Ensayo en testnet (opcional, ya ensayado con llaves desechables)

`ST14CTSJZNKZ7YTR6C84368J2QXRW8RC20K8V67HB` no tiene nada publicado ni STX en testnet: pide
STX al faucet (`curl -X POST "https://api.testnet.hiro.so/extended/v1/faucets/stx?address=ST14CTSJZNKZ7YTR6C84368J2QXRW8RC20K8V67HB"`)
y publica v2. El trait SIP-010 de mainnet no existe en testnet; `--trait` apunta a la copia publicada
en el ensayo del 20 dic 2026:

```bash
export STX_PRIVATE_KEY=<hex deployer testnet>
node scripts/publish.mjs --testnet --trait=STKRC2NREYHKM416HEREGRHQ4W64VP2C64SR3803 --wait
node scripts/call.mjs mint u100000000 ST14CTSJZNKZ7YTR6C84368J2QXRW8RC20K8V67HB --testnet --wait
node scripts/call.mjs block-principal ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG "ENSAYO" --testnet --wait
node scripts/call.mjs get-block-info ST2CY5V39NHDPWSXMW9QDT3HC3GD6Q6XX4CFRK9AG --read --testnet
```

## 4. Publicar v2 en mainnet

> **Hecho el 27 dic 2026, 02:08 UTC.** `SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2`, bloque Stacks
> 9833902, txid `0x06bda72f050805472477b1c47e5f6ba8c9327fc233acce179c4c2577cc10e3aa`, fee 0,1332 STX,
> `Clarity7 · Epoch41`. Tras publicar: owner, minter, compliance officer y cuenta bloqueada en el deployer,
> supply `u0`, sin pausa, y el código en cadena idéntico a `contracts/qusd-v2.clar`. Este paso no se repite;
> lo que sigue queda como referencia de cómo se hizo.

Pausa antes el bridge de TronDealer y el cron `qusd-sync`: firman con la misma llave y el mismo nonce,
y un publish con más fee reemplazaría un mint o burn pendiente. El script se niega a publicar si la
llave tiene transacciones en el mempool.

```bash
export STX_PRIVATE_KEY=<hex deployer mainnet>
node scripts/publish.mjs --dry      # muestra la transacción sin difundirla
node scripts/publish.mjs --wait     # ~0,13 STX de fee; termina con "Clarity7 · Epoch41"
```

**No** uses `clarinet deployments apply` ni los planes `*.mainnet-plan.yaml`: fijan Clarity 3 y la red
los rechaza desde Stacks 4.1. Confirma en el explorador y comprueba:

```bash
node scripts/call.mjs get-owner --read           # (ok SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2)
node scripts/call.mjs get-total-supply --read    # (ok u0)
```

Hasta que termine el paso 7 el contrato existe con supply 0 y todos los roles en el deployer.

## 5. Asignar roles (firma: deployer, en serie)

```bash
node scripts/call.mjs set-blocked-property-account SP1WFBS3FDQ6PW5QHSS951RY20A4YHFVWC1Q5YNB3 --wait
node scripts/call.mjs set-compliance-officer SP2J7CQBA1X225FNNQH5JDPXNV9R6J6R5DX5AXHQ9 --wait
node scripts/call.mjs get-blocked-property-account --read
node scripts/call.mjs get-compliance-officer --read
```

Sin `set-minter`: el minter sigue siendo el deployer. La rotación del owner se deja para el
paso 8, después del mint inicial: mientras el deployer sea owner y minter, cualquier
corrección es una sola llave.

## 6. Retirar v1 (firma: deployer)

Antes de la tercera llamada, sube en qpweb `public/qusd-v1-retired.json` (copia de `qusd.json`
con `"name": "QvaPayUSD (retired v1)"` y `"description": "Retired. Superseded by
SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2."`). Hoy el `token-uri` de v1 apunta a
`https://qvpay.me/qusd.json`.

```bash
node scripts/call.mjs burn u95150855000000 SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2 --v1 --wait
node scripts/call.mjs burn u210000000 SP3GPJR3SSX38HEPCMKCHKTAX4PG5PMA6AV0V5N3Q --v1 --wait
node scripts/call.mjs set-token-uri 'utf8:"https://qvapay.com/qusd-v1-retired.json"' --v1 --wait
node scripts/call.mjs get-total-supply --read --v1     # (ok u0)
```

## 7. Mint inicial = pasivo con clientes al corte (firma: minter = deployer)

1. En qpweb, `/admin/qusd/reserves` → "Capturar cifras de plataforma" da Σ balances + Σ
   ahorro (o `captureReserveFigures()`). Anota el timestamp: es el corte.
2. Congela depósitos y retiros el minuto de la captura (pausa de los crons `process-withdraw`
   y `qusd-sync`, y del bridge de TronDealer) para que el número no se mueva.
3. Mint a la wallet del minter, en unidades base (USD × 1e8), con memo del corte
   (`printf 'cut:2026-09-30T23:59Z' | xxd -p` da el hex; máximo 34 bytes):

```bash
# ejemplo: 793.033,71 USD → u79303371000000
node scripts/call.mjs mint-memo u79303371000000 SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2 0x6375743a323032362d30392d33305432333a35395a --wait
node scripts/call.mjs get-total-supply --read
```

4. Inserta la fila en `qusd_ledger` (`kind='mint'`, `ref_type='migration'`, `ref_id=<corte>`,
   `status='sent'`, txid) para que `qusd-sync` no la vea como faltante.

## 8. Rotar el owner a la llave fría (firma: deployer, luego fría)

Envía ~1 STX a la dirección fría antes. Verifica la dirección carácter por carácter: si hay
un error, basta con volver a llamar `transfer-ownership` con la correcta antes de que nadie
acepte (ensayado).

```bash
node scripts/call.mjs transfer-ownership SP…FRIA --wait
node scripts/call.mjs get-pending-owner --read   # (ok (some SP…FRIA))
```

`accept-ownership` lo firma la llave fría. Con Ledger no hay hex que exportar: conecta
Leather/Xverse en <https://explorer.hiro.so/sandbox/contract-call?chain=mainnet>, contrato
`SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2`, función `accept-ownership` (sin
argumentos, no mueve tokens) y firma en el dispositivo. Luego:

```bash
node scripts/call.mjs get-owner --read           # (ok SP…FRIA)
node scripts/call.mjs get-pending-owner --read   # (ok none)
```

Desde aquí el deployer solo es minter y ya no puede tocar roles ni la blocklist
(`set-minter` → `u100`, `block-principal` → `u109`, verificado en testnet).

## 9. Encender el ledger en qpweb

1. `scripts/providers/payment/trondealer-qusd.js`: `QUSD_CONTRACT = 'SP14CTSJZNKZ7YTR6C84368J2QXRW8RC20GSQ8KS2.qusd-v2'`.
2. `components/transparency/ReserveDisclosure.js` y `GeniusCompliance.js`: la dirección citada
   pasa a `qusd-v2`; la fila `orders-onchain` de GENIUS pasa a `status: 'live'`.
3. TronDealer: `/stx/mint` y `/stx/burn` contra `qusd-v2` (misma firma de funciones).
4. Vercel: `QUSD_LEDGER_ENABLED=queue`. Reanuda crons y bridge. Vigila `/admin/qusd` un día:
   neto del ledger ≈ supply on-chain ≈ Σ balances. Después `on`.

## 10. Comprobaciones finales

- `get-total-supply` de `qusd-v2` = mint inicial ± movimientos del día.
- Hiro indexa la metadata de `qusd-v2` sola (mismo `token-uri`); si tarda, espera.
  `qusd-notifier` no está publicado en mainnet.
- `/transparency/qusd` (informe de septiembre) cita el contrato nuevo; `/transparency/genius`
  muestra § 4(a)(6) onchain como vigente.
- Cierra en `docs/compliance-genius-marketing-checklist.md` (qpweb) las tres promesas de v1.

## Si algo sale mal

- El publish responde `versioned smart-contract deploys are not accepted since Stacks 4.1`: se envió
  con una herramienta que fija la versión de Clarity (Clarinet anterior a 4.2 o `@stacks/transactions`
  anterior a 7.8). No se difundió nada; usa `scripts/publish.mjs`.
- `publish.mjs` responde que la llave tiene transacciones pendientes: el bridge sigue activo. Páusalo y
  espera a que el mempool quede vacío.
- Transacción `abort_by_post_condition`: el script ya usa `PostConditionMode.Allow`; si la
  firmaste desde una wallet, repite con el script.
- Mint a una dirección equivocada (ensayado en testnet): el CCO hace `block-principal` +
  `seize` → la cuenta de propiedad bloqueada; `unblock-principal`; la cuenta bloqueada
  transfiere al minter; el minter hace `burn`.
- Llave caliente comprometida: `set-minter` a una nueva desde la fría; el minter nunca pudo
  quemar saldo ajeno ni tocar la blocklist.
- El CCO puede bloquear por error la wallet del minter: `mint` responde `u106` hasta que el CCO
  o el owner hagan `unblock-principal`.
