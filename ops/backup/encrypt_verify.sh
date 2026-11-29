#!/usr/bin/env bash
# تشفير AES-256 ثم التحقق: فك تشفير الملف المشفّر في الذاكرة ومقارنته بالأصل بايت ببايت وقراءة فهرسه. يُرفع المجلد upload/ فقط.
set -euo pipefail
: "${REQ:?}"; [ ${#BACKUP_PASSPHRASE} -ge 20 ] || { echo "::error::عبارة التشفير غير صالحة"; exit 1; }
PGBIN=${PGBIN:-/usr/lib/postgresql/17/bin}
[ -s prod.dump ] || { echo "::error::لا يوجد ملف نسخ مكتمل للتشفير"; exit 1; }
mkdir -p upload; O="upload/empirex-prod-$REQ.dump.gpg"
src=$(sha256sum prod.dump | cut -d' ' -f1)
printf '%s' "$BACKUP_PASSPHRASE" | gpg --batch --yes --no-symkey-cache --pinentry-mode loopback --passphrase-fd 0 --symmetric --cipher-algo AES256 --s2k-digest-algo SHA512 --s2k-count 65011712 -o "$O" prod.dump \
  || { rm -f "$O"; echo "::error::فشل التشفير — لن يُرفع شيء"; exit 1; }
[ -s "$O" ] || { rm -f "$O"; echo "::error::الملف المشفّر فارغ"; exit 1; }
head -c 64 "$O" | grep -aq "PGDMP" && { rm -f "$O"; echo "::error::الملف الناتج غير مشفّر"; exit 1; }
pk=$(gpg --batch --no-symkey-cache --pinentry-mode cancel --list-packets "$O" </dev/null 2>&1 || true)
grep -qE "symkey enc packet:.*cipher 9|AES256" <<<"$pk" || { rm -f "$O"; echo "::error::خوارزمية التشفير ليست AES-256"; exit 1; }
dec=$(printf '%s' "$BACKUP_PASSPHRASE" | gpg --batch --quiet --no-symkey-cache --pinentry-mode loopback --passphrase-fd 0 -d "$O" | sha256sum | cut -d' ' -f1)
[ "$dec" = "$src" ] || { rm -f "$O"; echo "::error::فك التشفير لا يطابق الأصل — لن يُرفع شيء"; exit 1; }
printf '%s' "$BACKUP_PASSPHRASE" | gpg --batch --quiet --no-symkey-cache --pinentry-mode loopback --passphrase-fd 0 -d "$O" | "$PGBIN/pg_restore" --list >/dev/null || { rm -f "$O"; echo "::error::الملف بعد فك التشفير غير قابل للقراءة"; exit 1; }
shred -u prod.dump
( cd upload && sha256sum "$(basename "$O")" > SHA256SUMS.txt )
awk '{print $1, "rows="$2, "md5="$3}' src_fp.txt > "upload/fingerprint-$REQ.txt"
echo "ENCRYPTED: AES-256 ✓  decrypt round-trip = original ✓  readable ✓"; cat upload/SHA256SUMS.txt
ls upload | grep -qv -E '\.dump\.gpg$|^SHA256SUMS\.txt$|^fingerprint-' && { echo "::error::ملف غير متوقع في upload/"; exit 1; } || true
