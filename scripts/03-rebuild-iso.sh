#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

OUT="Win10_Superlite_x64.iso"
ISO="iso"
KIND=$(cat artifact/base-kind.txt 2>/dev/null | tr -d '\r\n' || echo auto)

if [ ! -f "$ISO/boot/etfsboot.com" ]; then
  echo "ERRO: iso/boot/etfsboot.com nao encontrado (artifact iso-tree incompleto)"
  exit 1
fi

rm -f "$ISO/sources/install.wim" "$ISO/sources/install.esd"
cp artifact/install.wim "$ISO/sources/" 2>/dev/null || cp artifact/install.esd "$ISO/sources/"

cp scripts/unattend.xml "$ISO/autounattend.xml"
if grep -q '<!--USERDATA-->' "$ISO/autounattend.xml"; then
  python3 - "$ISO/autounattend.xml" "$KIND" <<'PY'
import sys
path, kind = sys.argv[1], sys.argv[2]
s = open(path, encoding='utf-8').read()
userdata = '<UserData><AcceptEula>true</AcceptEula></UserData>'
if kind == 'consumer':
    userdata = ('<UserData><AcceptEula>true</AcceptEula><ProductKey>'
                '<Key>VK7JG-NPHTM-C97JM-9MPGT-3V66T</Key>'
                '<WillShowUI>Never</WillShowUI></ProductKey></UserData>')
open(path, 'w', encoding='utf-8').write(s.replace('<!--USERDATA-->', userdata))
PY
fi

# sem "press any key" no boot
rm -f "$ISO/boot/bootfix.bin"

UEFI="efi/microsoft/boot/efisys_noprompt.bin"
[ -f "$ISO/$UEFI" ] || UEFI="efi/microsoft/boot/efisys.bin"
[ -f "$ISO/$UEFI" ] || { echo "ERRO: imagem EFI de boot nao encontrada"; exit 1; }

if [ -f "$ISO/sources/install.wim" ]; then
  SIZE=$(stat -c%s "$ISO/sources/install.wim")
  if [ "$SIZE" -ge 4294967296 ]; then
    echo "ERRO: install.wim >= 4 GiB; o job do WIM deveria ter exportado como ESD"
    exit 1
  fi
fi

xorriso -as mkisofs \
  -iso-level 3 \
  -full-iso9660-filenames \
  -joliet -joliet-long \
  -volid WIN10_SUPERLITE \
  -b boot/etfsboot.com -no-emul-boot -boot-load-size 8 -boot-info-table \
  -eltorito-alt-boot -e "$UEFI" -no-emul-boot \
  -o "$OUT" "$ISO"

ls -lh "$OUT"
