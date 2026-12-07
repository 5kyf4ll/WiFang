#!/bin/bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

REAL_USER="$1"
PROJECT_DIR="$2"
VENV_DIR="$PROJECT_DIR/venv"

# --- venv ---
if [[ ! -d "$VENV_DIR" ]]; then
    echo "[*] Creando entorno virtual en $VENV_DIR"
    sudo -u "$REAL_USER" python3 -m venv "$VENV_DIR"
else
    echo "[*] Reutilizando venv existente en $VENV_DIR"
fi

# --- pip/wheel ---
echo "[*] Actualizando pip y wheel..."
sudo -u "$REAL_USER" "$VENV_DIR/bin/pip" install --upgrade pip wheel setuptools

# --- requirements (sin --quiet, con reintentos) ---
if [[ ! -f "$PROJECT_DIR/requirements.txt" ]]; then
    echo "[!] No existe requirements.txt en $PROJECT_DIR"
    exit 1
fi

echo "[*] Instalando dependencias Python desde requirements.txt..."
sudo -u "$REAL_USER" "$VENV_DIR/bin/pip" install \
    --retries 10 --timeout 120 \
    -r "$PROJECT_DIR/requirements.txt"

# --- gpiod: intentar pip, avisar si falla ---
echo "[*] Asegurando gpiod..."
if ! sudo -u "$REAL_USER" "$VENV_DIR/bin/pip" install 'gpiod>=2.2.2,<3'; then
    echo "[!] Falló pip install gpiod. Instala el paquete del sistema:"
    echo "    sudo apt install -y libgpiod-dev gpiod"
fi

# --- verificación ---
echo "[*] Verificando imports..."
sudo -u "$REAL_USER" "$VENV_DIR/bin/python3" - <<'PYEOF'
import sys
missing = []
for mod in ("board", "busio", "adafruit_ssd1306", "PIL", "RPi.GPIO"):
    try:
        __import__(mod)
    except Exception as e:
        missing.append(f"{mod}: {e}")
if missing:
    print("[-] Imports fallidos:")
    for m in missing:
        print("   ", m)
    sys.exit(1)
print("[+] Todos los imports OK")
PYEOF

# --- wordlist ---
WORDLIST_GZ="$PROJECT_DIR/modules/wordlist.txt.gz"
WORDLIST_TXT="$PROJECT_DIR/modules/wordlist.txt"
if [[ -f "$WORDLIST_GZ" && ! -f "$WORDLIST_TXT" ]]; then
    echo "[*] Descomprimiendo wordlist..."
    sudo -u "$REAL_USER" gunzip -k "$WORDLIST_GZ"
    echo "[+] wordlist.txt listo"
elif [[ -f "$WORDLIST_TXT" ]]; then
    echo "[*] wordlist.txt ya existe, sin cambios"
else
    echo "[!] No se encontró wordlist.txt.gz ni wordlist.txt"
    echo "    Los ataques con diccionario fallarán hasta que la añadas."
fi

chown -R "$REAL_USER:$REAL_USER" "$VENV_DIR"
echo "[+] Entorno virtual listo."
