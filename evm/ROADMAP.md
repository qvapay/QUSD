# Roadmap · QUSD en BSC

Orden de trabajo para llevar el ecosistema de QvaPay a BSC: token, rampa, patrocinios, swap y LP, P2P. Cada fase tiene un criterio de salida; no se empieza la siguiente en mainnet sin cumplirlo. Estado al 28 dic 2026.

| Fase | Qué entrega | Estado |
|---|---|---|
| 1 | Token QUSD compatible con GENIUS, en mainnet | desplegado, código verificado y primeros 100 QUSD emitidos; faltan 4 decisiones, llaves definitivas, revisión legal y auditoría |
| 2 | Rampa entre el saldo QvaPay y la wallet en BSC | sin empezar (qpweb / TronDealer) |
| 3 | Gas patrocinado | contrato listo en el escrow; falta el relayer |
| 4 | Swap y LP en PancakeSwap v3 | script del pool escrito y ensayado en fork; falta crear el pool en mainnet y la política de liquidez |
| 5 | P2P con escrow | contrato y tests listos; faltan 2 decisiones, front-end, operación de disputas |
| 6 | Base | mismo código; después de la fase 5 |

## Fase 1 · Token compatible con GENIUS

El token es la base de todo lo demás. Es actualizable: la dirección no cambia, pero la llave del owner puede cambiar toda la lógica, así que esa llave es lo que más hay que proteger.

Hecho:

- [x] `src/QUSD.sol`: congelar, incautar, quemar por orden, impedir transferencias, pausa, cuatro roles, traspaso de owner en dos pasos, `permit`.
- [x] Congelamiento completo: una cuenta bloqueada tampoco aprueba, ni recibe aprobaciones, ni quema.
- [x] Tope de emisión (`mintAllowance`) que solo sube el owner.
- [x] Mapa de cumplimiento con un test por obligación: [docs/genius-compliance.md](docs/genius-compliance.md).
- [x] Token actualizable (proxy UUPS): solo el owner actualiza, el estado sobrevive y el layout de storage está fijado por un test.
- [x] Script de despliegue (`script/DeployQUSD.s.sol`): lógica + proxy; rechaza roles compartidos en mainnet.
- [x] Ensayo completo en testnet de BSC (27 dic 2026): despliegue, roles, aceptar ownership, emitir con tope, bloquear, incautar, quemar por orden, pausar y actualizar la lógica. Direcciones y pasos en [docs/deployments.md](docs/deployments.md); se repite con `script/rehearse-testnet.sh`.
- [x] Despliegue en mainnet (27 dic 2026): token `0x3CeFc72C4d7c07C4158D9BE1c0AE056eF71fF637`, supply 0 y tope de emisión 0. El owner aceptó desde una hardware wallet y el deployer quedó sin ningún rol.
- [x] Código verificado en BscScan y Sourcify (mainnet). El token de prueba de testnet queda sin verificar.
- [x] Primera emisión (28 dic 2026, 02:48 UTC): el owner fijó el tope en 100 QUSD y el minter emitió 100 QUSD con el memo `emision-001-2026-12-27`. Se hizo con las llaves provisionales y sin auditoría.

Decisiones tuyas (siguen abiertas tras la primera emisión; hay que cerrarlas antes de emitir a escala):

- [x] **Actualizable o inmutable**: actualizable (27 dic 2026), porque la regla de FinCEN sobre bloquear/congelar/rechazar sigue en propuesta.
- [ ] **Quién actualiza**: ¿owner multisig?, ¿timelock antes de cada actualización?
- [ ] **Llaves en BSC**: el owner está en una hardware wallet de una sola llave (¿multisig?). El minter, el oficial de cumplimiento y la cuenta de propiedad bloqueada son direcciones provisionales: hay que cambiarlas por las definitivas; la primera emisión se hizo con ellas.
- [ ] **Política del tope de emisión**: monto y cada cuánto se recarga.
- [ ] **Red de emisión principal**: BSC o Stacks. Define cómo suma el reporte de reservas.

Pendiente:

- [ ] Revisión del oficial de cumplimiento y de abogado sobre el mapa de cumplimiento.
- [ ] Auditoría externa del token.
- [ ] Cambiar a las llaves definitivas del minter, del oficial de cumplimiento y de la cuenta de propiedad bloqueada.
- [ ] Reporte de reservas en qpweb: sumar el supply de BSC al de Stacks.

Criterio de salida: token en mainnet, roles en sus llaves definitivas, auditoría sin hallazgos abiertos de severidad alta, y visto bueno escrito del oficial de cumplimiento.

## Fase 2 · Rampa saldo QvaPay ↔ BSC

Sin esto nadie tiene QUSD en su wallet. Vive en qpweb y TronDealer, no en este repo.

- [ ] Retirar a BSC: el saldo baja en el ledger y la tesorería transfiere QUSD al usuario (no se quema: el pasivo sigue vivo).
- [ ] Depositar desde BSC: el usuario envía QUSD a la tesorería y se acredita al tener finalidad.
- [ ] Rutas de TronDealer para BSC: emitir, quemar, transferir.
- [ ] Conciliación: saldo de tesorería en BSC = pasivos del ledger asignados a BSC.
- [ ] Screening de la wallet de destino antes de retirar.

Criterio de salida: un retiro y un depósito reales conciliados al centavo, con el cron de conciliación en verde una semana.

## Fase 3 · Gas patrocinado

- [x] El escrow acepta transacciones firmadas por el usuario y enviadas por un relayer (ERC-2771).
- [x] `openWithPermit`: bloquear QUSD sin tener BNB ni aprobación previa.
- [ ] Servicio relayer (qpweb): llave propia con BNB, límites por usuario y por día, lista de funciones patrocinables.
- [ ] Desplegar el forwarder.
- [ ] Alertas de saldo de BNB y de gasto anómalo.

Criterio de salida: un trade completo en testnet sin BNB en las wallets de los usuarios, con el límite por usuario activo.

## Fase 4 · Swap y LP

No lleva contrato propio: pool QUSD/USDT en PancakeSwap v3 al 0.01%.

- [x] Test en fork de mainnet: crear el pool a la par, sembrarlo y cambiar en ambos sentidos.
- [x] Script para crear y sembrar el pool: `script/SeedPancakePool.s.sol`. Crea el pool a 1:1 exacto y pone la liquidez en la misma transacción; paga la wallet que firma y la posición queda en otra dirección. Ensayado en fork con 1,000 QUSD y 1,000 USDT en ±0.1%: entran 995.60 QUSD y 1,000 USDT, y un swap de 500 cuesta 0.035%.
- [ ] Crear el pool en mainnet.
- [ ] Política de liquidez: capital propio (no reservas), rango, quién custodia la posición.
- [ ] Monitoreo de la paridad y del saldo del pool.
- [ ] Swap patrocinado USDT → QUSD: USDT en BSC no tiene `permit`. Elegir entre dar BNB la primera vez o cuentas delegadas (EIP-7702).
- [ ] Listado en agregadores y en la lista de tokens de PancakeSwap.

Criterio de salida: pool en mainnet con la liquidez acordada, alerta de paridad activa, y un swap de 500 QUSD con menos de 0.1% de costo total.

## Fase 5 · P2P

- [x] `src/QusdP2PEscrow.sol`: abrir, tomar, marcar pagado, liberar, cancelar, disputar, resolver.
- [x] Compliance: sin pagos si una parte está bloqueada; incautación por trade.
- [ ] **Decisión: acceso abierto o solo wallets verificadas.**
- [ ] **Decisión: quién es el árbitro** (llave distinta del owner y del oficial de cumplimiento).
- [ ] Revisión del oficial de cumplimiento de las reglas de incautación.
- [ ] Front-end y RPC propios (los oficiales bloquean Cuba).
- [ ] Indexador de eventos y operación de disputas.
- [ ] Auditoría externa del escrow.
- [ ] Lanzamiento con tope por trade.

Criterio de salida: trades reales con tope bajo durante dos semanas, con al menos una disputa resuelta de principio a fin.

## Fase 6 · Base

Mismo Solidity. El par sería QUSD/USDC porque casi no hay USDT en Base, y la finalidad dura tarda ~15 min, lo que pesa en la rampa.

## Fuera de este roadmap, pero con fecha

El 18 ene 2027 entra en vigor la ley. En Stacks, `qusd-v2` está publicado pero el runbook sigue a medias: roles sin asignar y v1, que no tiene controles, sin retirar. Ver `../stacks-old/docs/deploy-v2.md`.
