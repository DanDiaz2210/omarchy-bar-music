# omarchy-bar-music

Módulo QML personalizado de reproductor de música y visualizador de audio para la barra de **Omarchy** (Quickshell).

## Características

- **Detección universal MPRIS:** funciona con navegadores (Zen Browser, Firefox, Chromium, Brave, etc.) y reproductores locales (Spotify, mpv, VLC, etc.) combinando `Quickshell.Services.Mpris` y `playerctl --follow`.
- **Visualizador compacto en la barra:** muestra 5 barras verticales animadas al ritmo de la música con `cava` en modo `raw` (con animación suave de respaldo si `cava` no está instalado o no recibe audio). En pausa muestra barras discretas y se oculta si no hay reproducción activa.
- **Controles al hacer hover:** al pasar el cursor muestra botones clicables de **Anterior**, **Play/Pausa** y **Siguiente**, más tooltip con título y artista completos.
- **Título con desplazamiento (marquee):** espacio compacto (`116px`) junto a las barras que desplaza suavemente nombres largos para leerlos completos sin ocupar la barra.
- **Popup minimalista (clic sobre el título):**
  - Título y artista completos sin recorte.
  - **Visualizador espectro de 20 barras** estilo VU meter con degradado vertical de 5 colores (**verde → azul → amarillo → naranja → rojo**).
  - Barra de progreso clicable con tiempo transcurrido y duración total.
  - Controles de transporte y salto de **-5s / +5s**.
  - **Controles de volumen** (mute, `-`, `+`, barra arrastrable/rueda del mouse y porcentaje) sincronizados en vivo con PipeWire.
  - Se cierra con clic en cualquier espacio libre (incluida la barra superior) o con `Esc`.
- **Integración nativa con el tema de Omarchy:** sigue `bar.foreground` y `bar.fontFamily` en vivo.

## Requisitos

- **Omarchy** (Quickshell bar)
- `playerctl` (requerido para seguimiento y seek ±5s)
- `cava` (opcional, recomendado para visualización real del audio)

En Arch / Omarchy:

```bash
sudo pacman -S --needed playerctl cava
```

## Instalación

### Opción rápida

```bash
git clone https://github.com/DanDiaz2210/omarchy-bar-music.git
cd omarchy-bar-music
./install.sh
```

### Opción manual

1. Copia `music.qml` a tu carpeta de módulos personalizados de la barra:

```bash
mkdir -p ~/.config/omarchy/bar/modules
cp music.qml ~/.config/omarchy/bar/modules/
```

2. Registra el módulo en `~/.config/omarchy/shell.json` dentro de `bar.layout.left` (por ejemplo, justo después de `omarchy.workspaces`):

```json
"left": [
  { "id": "omarchy.menu" },
  { "id": "omarchy.workspaces" },
  { "id": "music", "type": "qml" }
]
```

3. Recarga la barra:

```bash
omarchy-restart-shell
```

## Personalización rápida

Dentro de `music.qml` puedes ajustar fácilmente:
- `maxLabelWidth: 116` — ancho máximo del título desplazable en la barra.
- Los colores del degradado en el `Gradient` del espectro de 20 barras.

## Licencia

MIT
