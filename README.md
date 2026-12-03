# Mac en català · beta 0.1.2

**Beta experimental.** La compatibilitat no està garantida. Fes una còpia del Mac abans de canviar preferències i utilitza l’eina sota la teva responsabilitat. L’app guarda còpies dels canvis propis per poder-los desfer. No és una eina d’Apple ni activa Apple Intelligence en català.

## Descàrrega

[Baixa Mac en català beta 0.1.2 (ZIP)](https://github.com/lughdailh/mac-en-catala/releases/download/v0.1.2/Mac-en-catala-beta-0.1.2.zip) · [Notes de la versió](https://github.com/lughdailh/mac-en-catala/releases/tag/v0.1.2)

És una beta sense garantia. La fem servir i l'hem provat de manera limitada en un Mac propi: arrencada, avís inicial, inventari i previsualització. També s'han provat amb simulacions l'aplicació i la reversió de preferències. No ens fem responsables dels danys o pèrdues que en puguin derivar, en la mesura que la llei ho permet. No s'ha verificat l'ús d'Apple Intelligence després del canvi en un Mac net amb les proteccions de fàbrica.

## Què fa

1. **Interfície de macOS.** Mostra l’idioma principal del Mac i el de Siri (si la preferència és llegible). Per al pedaç, tots dos han de tenir la mateixa variant del castellà. Canvia’ls pels Ajustos del Sistema si cal. L’app pot configurar Finder, Dock, Centre de control, Spotlight, Centre de notificacions i ginys del sistema quan ja disposen dels recursos de català i no hi ha una preferència explícita. No canvia l’idioma global, Siri, la regió, l’elegibilitat ni cap fitxer del sistema; tampoc configura ni intercepta l’app Ajustos del Sistema. Desa la feina i tanca i torna a obrir la sessió per veure el resultat.
2. **Aplicacions.** Escaneja Aplicacions, Aplicacions del sistema i la carpeta d’aplicacions de l’usuari quan existeix. Cerca i selecciona quines vols provar en català. La detecció es basa en recursos o localitzacions declarades; que hi hagi recursos no garanteix que tota l’app estigui traduïda ni que respecti la preferència. No es canvien apps que ja tenen una preferència explícita. Tanca i torna a obrir les afectades.
3. **Desfer.** Botons independents per a la interfície i per a l’última tanda d’apps. Només desfan canvis d’aquesta beta, no els scripts executats abans. L’eina conserva els valors que hagis modificat després del pedaç i no tanca processos. Si s’atura a mig aplicar, conserva la còpia per restaurar.

Apple Intelligence requereix un Mac compatible i macOS i Siri en el mateix idioma admès. No s’hi afegeix el català i l’app no comprova si Apple Intelligence realment funciona. Prova’l manualment en castellà després d’aplicar els canvis. [Requisits oficials](https://support.apple.com/en-gb/121115).

## Requisits i estat

- Apple silicon i macOS 15.1 o superior com a requisit mínim de l’executable. Proves de desenvolupament en un Mac amb macOS 27.2.1; altres versions, i un Mac amb les proteccions de fàbrica, pendents de validar.
- La fase 1 requereix Python 3 instal·lat via Command Line Tools d’Xcode, Xcode a Aplicacions o Homebrew a la ruta estàndard d’Apple silicon. La fase 2 no requereix Python.
- No necessita permisos d’administrador i no demana que es desactivi cap protecció.
- El ZIP de la versió beta està signat amb Developer ID, però encara no està notaritzat. Gatekeeper el pot bloquejar quan el baixis. Si passa, no desactivis cap protecció: pots inspeccionar el codi i compilar-lo localment amb Xcode, o esperar una versió notaritzada.
- No s’han provat en equips de tercers ni la traducció final de tots els components ni la continuïtat d’Apple Intelligence. El pedaç preexistent d’aquest Mac s’ha deixat intacte.

## Procedència

La fase d’interfície deriva de l’adaptació **perapp-ca**, basada en **perapp-zh** de SkyBlue997. Es conserva la llicència Apache 2.0 i consta el commit original a UPSTREAM.txt. Aquesta beta elimina el gestor d’enllaços, l’agent d’Ajustos, la traducció de la pantalla d’inici de sessió i els reinicis forçats; utilitza còpies de seguretat independents i conserva les preferències explícites. No inclou RegionSpoof ni fragments per modificar l’elegibilitat.

Per compilar a partir del codi font amb Xcode: `./build.sh`.
