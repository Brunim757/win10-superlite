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

# O etfsboot.com da Microsoft procura o BOOTMGR no UDF do ISO oficial.
# Sem -udf o boot em BIOS (VirtualBox/QEMU) para no cursor piscando com
# "CDBOOT: Couldn't find BOOTMGR". E nunca use -boot-info-table: ele
# sobrescreve 56 bytes do codigo do etfsboot e o boot nem sai do lugar.
genisoimage \
  -iso-level 3 \
  -full-iso9660-filenames \
  -joliet -joliet-long \
  -udf \
  -volid WIN10_SUPERLITE \
  -b boot/etfsboot.com -no-emul-boot -boot-load-size 8 \
  -eltorito-alt-boot -e "$UEFI" -no-emul-boot \
  -o "$OUT" "$ISO"

python3 - "$OUT" "$ISO/boot/etfsboot.com" "$ISO/$UEFI" <<'PY'
import struct, sys

iso, etfsrc, efisrc = sys.argv[1], sys.argv[2], sys.argv[3]
S = 2048
with open(iso, 'rb') as f:
    head = f.read(64 * S)
    if b'BEA01' not in head or b'NSR02' not in head:
        sys.exit('ERRO: ISO sem UDF; o etfsboot nao vai achar o BOOTMGR')
    bootrec = None
    for sec in range(17, 32):
        vd = head[sec * S:(sec + 1) * S]
        if vd[0] == 0 and vd[1:6] == b'CD001':
            bootrec = vd
            break
    if not bootrec:
        sys.exit('ERRO: registro El Torito nao encontrado')
    cat = struct.unpack('<I', bootrec[0x47:0x4b])[0]
    f.seek(cat * S)
    catalog = f.read(128)
    if len(catalog) < 128 or catalog[30:32] != b'\x55\xaa':
        sys.exit('ERRO: catalogo El Torito invalido')

    # Entrada BIOS (PC-BIOS x86): etfsboot.com tem que estar byte a byte igual
    # ao original. -boot-info-table grava 56 bytes no offset 8 e quebra o boot.
    lba = struct.unpack('<I', catalog[32 + 8:32 + 12])[0]
    f.seek(lba * S)
    bios = f.read(len(open(etfsrc, 'rb').read()))
    if bios != open(etfsrc, 'rb').read():
        sys.exit('ERRO: etfsboot foi alterado no ISO')

    # Secao EFI: cabecalho 0x91 com platform id 0xEF seguido da entrada de boot
    if catalog[64:66] != b'\x91\xef' or catalog[96] != 0x88:
        sys.exit('ERRO: entrada de boot UEFI ausente no catalogo')
    lba = struct.unpack('<I', catalog[96 + 8:96 + 12])[0]
    f.seek(lba * S)
    efi_data = open(efisrc, 'rb').read()
    if f.read(len(efi_data)) != efi_data:
        sys.exit('ERRO: imagem EFI alterada no ISO')
print('ISO OK: UDF presente, El Torito BIOS e UEFI intactos')
PY

ls -lh "$OUT"
