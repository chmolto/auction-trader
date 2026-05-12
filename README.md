# AuctionTrader

<p align="center">
  <img src="Media/logo.png" alt="AuctionTrader logo" width="420">
</p>

<p align="center">
  <img src="Media/mascot.png" alt="AuctionTrader mascot" width="320">
  <br>
  <em>El trader oficial de AuctionTrader.</em>
</p>

Detector de **oportunidades de arbitraje** en la Casa de Subastas (Auction House) de World of Warcraft 3.3.5a (WotLK). Es una extensión sobre [Auctionator](https://www.curseforge.com/wow/addons/auctionator-classic-wrath): reutiliza su base de datos histórica de precios y, cada vez que Auctionator termina un escaneo, AuctionTrader compara los listings actuales contra la **mediana histórica** del mismo ítem y te avisa de los listings que están claramente por debajo del precio normal del mercado.

> **Versión:** 0.1.0 · **Interface:** 30300 (WotLK 3.3.5a) · **Dependencia obligatoria:** Auctionator

---

## Tabla de contenidos

1. [¿Qué hace exactamente?](#qué-hace-exactamente)
2. [Instalación](#instalación)
3. [Uso rápido](#uso-rápido)
4. [Comandos slash](#comandos-slash)
5. [Configuración](#configuración)
6. [Cómo funciona por dentro](#cómo-funciona-por-dentro)
7. [Categorías y items rastreados](#categorías-y-items-rastreados)
8. [Lectura del panel y el tooltip](#lectura-del-panel-y-el-tooltip)
9. [Estructura del proyecto](#estructura-del-proyecto)
10. [Resolución de problemas](#resolución-de-problemas)
11. [Limitaciones conocidas](#limitaciones-conocidas)
12. [Roadmap](#roadmap)

---

## ¿Qué hace exactamente?

Cuando estás en la Casa de Subastas:

- **Escucha** los escaneos de Auctionator (full scan, partial scan, shopping list y dbinited).
- **Calcula** el precio "normal" de cada item rastreado usando la **mediana** de los precios diarios de los últimos N días guardados por Auctionator (por defecto 14).
- **Filtra** los listings cuyo precio por unidad está al menos un X% por debajo de esa mediana (por defecto 25%) y cuyo ahorro absoluto supera un mínimo configurable (por defecto 25s).
- **Muestra** las oportunidades en un panel ordenado por descuento, anclado a la derecha del frame de la AH.
- **Notifica** por chat y por sonido **una sola vez por oportunidad** (anti-spam con TTL de 1h).
- Cada fila tiene un botón **Buscar** que lanza la búsqueda del item directamente en Auctionator (con fallback a la búsqueda nativa de Blizzard si Auctionator no respondiera).

El addon **no compra nada automáticamente**. Es puramente informativo: te avisa, tú decides.

---

## Instalación

1. Asegúrate de tener **Auctionator** instalado y funcionando (sin él, AuctionTrader no arranca).
2. Copia la carpeta `AuctionTrader/` a:
   ```
   <WoW>\Interface\AddOns\AuctionTrader\
   ```
   Estructura esperada dentro de `AddOns\AuctionTrader\`:
   ```
   AuctionTrader.toc
   AuctionTrader.lua
   Categories.lua
   Localization.lua
   Notifications.lua
   OpportunityEngine.lua
   UI\MainPanel.lua
   UI\Settings.lua
   ```
3. Inicia WoW. Al loguear deberías ver en el chat:
   ```
   [AuctionTrader] v0.1.0 cargado. /at para configurar.
   ```
   Si en su lugar ves un mensaje rojo diciendo que **Auctionator no se detectó**, revisa que Auctionator esté habilitado en la pantalla de selección de personajes (AddOns → marcado).

---

## Uso rápido

1. Abre la Casa de Subastas. El panel de oportunidades aparecerá vacío.
2. Lanza un **escaneo de Auctionator** (por ejemplo "Scan All" o cualquier shopping list que ya tengas configurada). AuctionTrader se engancha automáticamente al final del escaneo.
3. A medida que Auctionator vaya completando el escaneo, las oportunidades aparecerán en el panel ordenadas por mayor descuento. Si hay alguna nueva (no vista antes), oirás un sonido y verás un mensaje en el chat tipo:
   ```
   [AuctionTrader] 3 oportunidad(es): [Frostweave Cloth] (-38%, 12g 4s), [Saronite Ore] (-29%, 8g 0s), [Eternal Fire] (-26%, 4g 50s)
   ```
4. Haz clic en **Buscar** de cualquier fila para que Auctionator filtre la AH a ese ítem.

> ⚠️ Si acabas de instalar el addon y no tienes histórico de Auctionator, las oportunidades **no aparecerán** hasta que Auctionator acumule al menos 5 días distintos de datos para el ítem (parámetro configurable). Es normal — el addon necesita una mediana fiable antes de alertar.

---

## Comandos slash

| Comando | Acción |
|---|---|
| `/at` o `/auctiontrader` | Abre/cierra el panel de configuración |
| `/at rescan` | Re-evalúa la BD de Auctionator **sin** pedir un nuevo escaneo en el servidor. Limpia el caché de "vistas" para que las oportunidades reales vuelvan a sonar |
| `/at debug` | Imprime diagnóstico en el chat: realm/faction key, total de ítems en la BD, cuántos están rastreados, cuántos tienen mediana válida, cuántos son candidatos, y muestras de hasta 5 items con sus precios para que veas si los umbrales están bien |

`/at debug` es tu mejor amigo cuando algo no funciona como esperas. Te dirá si el problema es:

- **AUCTIONATOR_PRICE_DATABASE = nil** → Auctionator no ha guardado nada todavía.
- **Sin entrada de realm en la BD** → la key `realm_faction` que usa AuctionTrader no coincide con lo que tiene Auctionator (te lista las keys disponibles).
- **0 con market válido** → la ventana histórica es demasiado corta o `minHistorySamples` muy alto.
- **0 candidatos** → simplemente no hay listings infraprecio hoy, o tu umbral es demasiado estricto.

---

## Configuración

Abre el panel con `/at`. Todos los valores se guardan en `AuctionTraderDB` (SavedVariables).

| Opción | Default | Rango | Qué hace |
|---|---|---|---|
| **Umbral % bajo mercado** (`thresholdPct`) | 25 | 5–80, paso 5 | Descuento mínimo respecto a la mediana para que un listing cuente como oportunidad. Con 25, un listing debe estar a ≤75% del precio mediano. |
| **Ahorro mínimo** (`minAbsoluteSavingCu`) | 25 silver | 0–1000 s, paso 25 | Ahorro absoluto mínimo de toda la oportunidad (ppu × stack en escaneos detallados; ppu × 5 conservador en fullscan sin info de stack). Evita alertar por descuentos enormes sobre items que valen 2 cobres. |
| **Ventana histórica (días)** (`historyWindowDays`) | 14 | 3–30 | Número de días hacia atrás que se consideran para construir la mediana. Más largo = más estable, pero menos reactivo a cambios reales de mercado. |
| **Mín. días con datos** (`minHistorySamples`) | 5 | 1–20 | Si Auctionator no tiene al menos N días distintos con precio para un item dentro de la ventana, se ignora (no hay mediana fiable). |
| **Categorías activas** | todas ON | – | Activa/desactiva por categoría (minería, herboristería, tejido, cuero, encantamiento, cocina, gemas). |
| **Sonido** (`notify.sound`) | ON | – | Reproduce un sonido al detectar oportunidades nuevas. |
| **Mensaje de chat** (`notify.chat`) | ON | – | Imprime las nuevas oportunidades en el chat. |

El sonido por defecto es `Sound\Doodad\BellTollHorde.wav`. Si quieres cambiarlo, edita manualmente `AuctionTraderDB.notify.soundFile` (no hay UI para ello todavía).

---

## Cómo funciona por dentro

### Hook con Auctionator

En `PLAYER_LOGIN`, el addon llama a `Atr_RegisterFor_DBupdated`. Auctionator invoca este callback cada vez que termina un escaneo, pasando `(num, kind, binfo)` donde `kind` es `partialscan`, `fullscan`, `dbinited` o similar.

Si `Atr_RegisterFor_DBupdated` no existe, el addon imprime el aviso en rojo y no hace nada más — Auctionator no está cargado o tiene una versión incompatible.

### Cálculo del precio "normal" (mediana móvil)

Auctionator guarda por realm/facción/item, para cada día desde el 15-nov-2010, dos puntos:

- `L<dia>`: el precio bajo del día
- `H<dia>`: el precio alto del día

`OpportunityEngine:ComputeRollingMarket(itemName)` hace:

1. Calcula el "día actual" Auctionator (`floor((time() - epoch) / 86400)`).
2. Recorre `today - windowDays` hasta `today` y coge `L<d>` (preferido) o `H<d>` como fallback.
3. Si hay al menos `minHistorySamples` puntos, devuelve la **mediana** (no la media). La mediana es robusta a outliers — un día con un listing inflado destroza la media aritmética, pero apenas mueve la mediana.

Esto significa que el precio de referencia que usa AuctionTrader es el precio **al que la gente realmente compra**, no el precio que algunos vendedores aspiran a cobrar.

### Detección de oportunidades

Dos rutas según el tipo de escaneo (`OpportunityEngine:OnAuctionatorScan`):

**Vía 1 — `gAllScans` (escaneos individuales / shopping list)**
- Auctionator deja en `gAllScans` los listings detallados (`sortedData`) con `stackSize`, `itemPrice`, `buyoutPrice`.
- Para cada item rastreado: calcula la mediana, y por cada listing comprueba si `ppu ≤ mediana × (1 - thresholdPct)`. Si el ahorro total `(mediana - ppu) × stack` supera `minAbsoluteSavingCu`, emite oportunidad con `source = "scan"`.

**Vía 2 — fullscan/dbinited (sin `sortedData`)**
- Cuando se hace un Scan All, `gAllScans` queda vacío. Se itera el DB de Auctionator del realm directamente.
- Para cada item: solo hay `mr` (current lowest price), sin info de stack.
- Se aplica el mismo umbral porcentual y, como el stack es desconocido, se usa un **multiplicador conservador de 5 unidades** para decidir si el ahorro merece alertar. `source = "db"`, `stackSize = 0` (lo verás como `?` en el panel; pulsa Buscar para ir a buscarlo en Auctionator y ver el stack real).

Resultados ordenados por `discountPct` descendente y enviados al panel + `Notifications:Emit`.

### Anti-spam de notificaciones (`Notifications.lua`)

Cada oportunidad tiene un `hash`:
- Modo scan: `itemID:stack:buyout` (un listing concreto, identificado por su precio total).
- Modo DB: `itemID:db:mr` (precio mínimo actual del item).

`AuctionTraderDB.seenOpportunities[hash] = timestamp`. Si ya está dentro del TTL de 1h, no vuelve a sonar/imprimir. Pasada la hora, se olvida. `/at rescan` limpia esta tabla manualmente para forzar que vuelvan a sonar.

### Búsqueda segura en Auctionator (`MainPanel:SearchItem`)

Llamar directamente a `Atr_SearchAH` crashea si la pestaña Buy de Auctionator no está activa (bug conocido: `Atr_FindTabIndex` devuelve 0). El addon hace la búsqueda en cuatro pasos, todos envueltos en `pcall` por si Auctionator cambia su API interna:

1. Localiza la pestaña con `auctionatorTab == 1` (Buy) iterando `AuctionFrameTab4..20`.
2. La activa con `:Click()` para garantizar el contexto correcto.
3. Crea/reutiliza una shopping list temporal `"AuctionTrader_Pick"` vía `Atr_SList.create` y le añade el item entrecomillado.
4. Llama a `Atr_SetSearchText("{ AuctionTrader_Pick }")` y dispara `Atr_Search_Onclick()`.

Si no encuentra la pestaña Buy de Auctionator, hace fallback a la búsqueda nativa de Blizzard (`BrowseName:SetText` + `AuctionFrameBrowse_Search`).

---

## Categorías y items rastreados

Definidos en [`Categories.lua`](AuctionTrader/Categories.lua). Si un item no aparece en ninguna categoría activa, AuctionTrader lo ignora (no calcula su mediana ni emite oportunidades para él).

| Categoría | Ejemplos |
|---|---|
| `mining` | Cobalt/Saronite/Titanium Ore + bars, materiales TBC (Fel Iron, Adamantite, Khorium, Eternium), Thorium, Truesilver, Mithril |
| `herbalism` | Goldclover, Adder's Tongue, Tiger Lily, Lichbloom, Icethorn, Talandra's Rose, Frost Lotus, Deadnettle, hierbas TBC (Felweed, Mana Thistle…) y vanilla (Dreamfoil, Icecap, Arthas' Tears…) |
| `cloth` | Frostweave + Bolt, Netherweave, Runecloth, Mageweave, Silk, Wool, Linen |
| `leather` | Borean + Heavy Borean, Arctic Fur, Knothide, Rugged, Thick, Heavy |
| `enchanting` | WotLK: Infinite Dust, Cosmic Essences, Dream Shards, Abyss Crystal. TBC: Arcane Dust, Planar Essences, Prismatic Shards, Void Crystal. Vanilla: Illusion Dust, Eternal Essences, Brilliant Shards, Nexus Crystal |
| `cooking` | Pescados de Northrend (Sculpin, Cuttlefish, Borean Man O' War, Glacial Salmon, Nettlefish, Imperial Manta Ray…), Northern Spices, carnes (Worg Haunch, Rhino Meat, Mammoth, Shoveltusk, Chilled Meat) |
| `gems` | Epic raw WotLK (Cardinal Ruby, Majestic Zircon, Eye of Zul, King's Amber, Dreadstone, Ametrine), rare raw (Bloodstone, Sun Crystal, Huge Citrine, Chalcedony, Shadow Crystal), Eternals (Air/Earth/Shadow/Life/Fire/Water) |

Para añadir un item: edita `Categories.lua`, añade el `itemID` a la categoría que prefieras y recarga (`/console reloadui`).

---

## Lectura del panel y el tooltip

Una fila del panel se ve así:

```
[Frostweave Cloth] × 20   3g50s   -38%   28g
```

- **Item × stack** (link clickable cuando el escaneo es detallado; `?` como stack si viene de fullscan).
- **Precio por unidad** del listing.
- **-%** descuento respecto a la mediana.
- **Ahorro total** del listing (o ahorro/unidad en modo DB).

Al pasar el ratón por encima, el tooltip muestra:

- **Mercado (mediana de N días):** precio de referencia y cuántos días de datos hay.
- **Confianza:**
  - 🟢 **alta** — ≥7 días de datos en la ventana
  - 🟡 **media** — 4–6 días
  - 🔴 **BAJA — verifica manualmente** — <4 días: la mediana es poco fiable, trátala como sugerencia, no como verdad
- **Listing:** `precio/u × stack = total`
- **Descuento y ahorro**

El botón **Buscar** a la derecha cambia a la pestaña Buy de Auctionator y busca el ítem.

---

## Estructura del proyecto

```
AuctionTrader/
├── AuctionTrader.toc            # Metadatos del addon, orden de carga, SavedVars
├── AuctionTrader.lua            # Entry point: defaults, eventos, slash commands, hook Auctionator
├── Localization.lua             # Stub i18n (passthrough actualmente)
├── Categories.lua               # Item IDs agrupados + AT:IsItemTracked
├── OpportunityEngine.lua        # Cálculo de mediana y detección de oportunidades
├── Notifications.lua            # Anti-spam, sonido, mensaje de chat
└── UI/
    ├── MainPanel.lua            # Panel anclado a la AH con lista + tooltip + Buscar
    └── Settings.lua             # Panel de configuración (/at)
```

Orden de carga (importante por dependencias entre archivos): el `.toc` carga `Localization → Categories → OpportunityEngine → Notifications → UI/MainPanel → UI/Settings → AuctionTrader` para que cuando el entry point registre eventos, todos los namespaces existan.

Todos los archivos exponen su API bajo la tabla global `AuctionTrader`:
- `AuctionTrader.OpportunityEngine` — motor de detección
- `AuctionTrader.MainPanel` — panel principal
- `AuctionTrader.Settings` — UI de configuración
- `AuctionTrader.Notifications` — emisor de notificaciones
- `AuctionTrader.Categories` / `AuctionTrader.ItemToCategory` / `AuctionTrader:IsItemTracked(id)`
- `AuctionTrader.db` — alias a `AuctionTraderDB` (SavedVariables)
- `AuctionTrader.MoneyText(c)` — helper de formato `Xg Ys Zc`

---

## Resolución de problemas

### "Auctionator no detectado"
El mensaje rojo en login indica que `Atr_RegisterFor_DBupdated` no existe. Causas habituales:
- Auctionator no instalado o no activado para el personaje actual.
- Versión de Auctionator demasiado antigua/nueva que cambió el nombre del callback.
- Carpeta de Auctionator mal nombrada en `AddOns\` (debe ser `Auctionator`).

### "No me salen oportunidades nunca"
Ejecuta `/at debug`:
- Si `BD total = 0` o `tracked = 0`: Auctionator todavía no ha escaneado nada de tu realm, o tus categorías están desactivadas.
- Si `tracked > 0` pero `withMarket = 0`: histórico fino. Baja `minHistorySamples` (p.ej. a 3) o sube `historyWindowDays`.
- Si `withMarket > 0` pero `candidates = 0`: nadie está vendiendo por debajo del umbral. Baja `thresholdPct` (p.ej. de 25 a 15) y vuelve a probar con `/at rescan`.

### "Suena el aviso pero el panel está vacío"
El panel sólo se hace visible cuando la AH está abierta (`AUCTION_HOUSE_SHOW`). Si fue un escaneo en segundo plano con la AH cerrada, las oportunidades se procesan pero el panel queda oculto. Abre la AH y se mostrarán.

### "El botón Buscar no hace nada / la pestaña no cambia"
Probablemente Auctionator cambió su API interna. Mira el comportamiento del fallback nativo: si tampoco busca, abre un issue indicando tu versión de Auctionator.

### "Aparecen muchas oportunidades fantasma de items que ya no están"
Modo DB (fullscan) trabaja sobre `mr` (precio mínimo histórico actual del DB), que Auctionator puede no actualizar instantáneamente. Pulsa **Buscar** para validar el precio real antes de comprar.

---

## Limitaciones conocidas

- **No detecta dispersión de precios**: si la mediana es 1g y hay un listing a 0.5g, alerta — aunque el segundo listing más barato esté a 5g (lo que indicaría que el primero podría ser un error real o un bot). Aún así, la confianza en el tooltip da una pista (poca muestra = poca confianza).
- **Modo DB no conoce stacks**. Es por seguridad — usa un multiplicador conservador para decidir el ahorro, pero podría alertar por un listing de 1 unidad. Siempre verifica con **Buscar**.
- **Solo items pre-cargados**. Items fuera de las 7 categorías de `Categories.lua` no se rastrean. Es deliberado: filtrar solo lo que tú quieras tradear evita ruido.
- **No tiene en cuenta el deposit fee** ni los precios de venta a vendor — el "ahorro" es ahorro respecto al precio de mercado, no profit garantizado si tu plan es revender.
- **No es backwards-compatible más allá de 3.3.5a** (Interface 30300). Para retail / TBC Classic el código podría necesitar pequeñas adaptaciones a la API de Auctionator de esa versión.

---

## Roadmap

Ideas para versiones futuras (no comprometidas):

- Whitelist/blacklist manual de items específicos sin necesidad de editar `Categories.lua`.
- Histograma de precios en el tooltip (mostrar dispersión, no solo mediana).
- Cálculo de ROI estimado para items con disenchant / milling / prospecting predecible.
- Configurable: sonido personalizado vía dropdown, no editando SavedVars a mano.
- i18n real (Localization.lua hoy es un passthrough).
- Logs persistentes de oportunidades para análisis posterior.

---

## Licencia

Sin licencia explícita declarada. Si lo redistribuyes, mantén la atribución (`## Author: Ch` en el TOC).
