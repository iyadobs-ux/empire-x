#!/usr/bin/env bash
# طلب نسخ لمرة واحدة: يُقبل فقط إذا (1) أضاف هذا الـpush السطر الأول «RUN <YYYYMMDD-HHMM>» (UTC)، (2) عمر الطلب ≤ 120 دقيقة،
# (3) لم يُنتج هذا الرقم نسخة من قبل (لا Artifact بنفس الاسم، حتى لو انتهت صلاحيته). أي شيء آخر = لا تشغيل.
# الاستخدام: request_check.sh <before_sha> <after_sha>   (يحتاج git، و gh مع GH_TOKEN و GITHUB_REPOSITORY)
set -euo pipefail
BEFORE="$1"; AFTER="$2"; F=ops/backup-request.txt; NOW=${NOW_EPOCH:-$(date -u +%s)}
out(){ echo "run=$1" >> "${GITHUB_OUTPUT:-/dev/stdout}"; [ -n "${2:-}" ] && echo "id=$2" >> "${GITHUB_OUTPUT:-/dev/stdout}"; echo "$3"; exit 0; }
first=$(head -n1 "$F" | tr -d '\r')
[[ "$first" =~ ^RUN\ ([0-9]{8}-[0-9]{4})$ ]] || out false "" "لا طلب: السطر الأول ليس RUN <YYYYMMDD-HHMM>"
ID="${BASH_REMATCH[1]}"
if [[ "$BEFORE" =~ ^0+$ ]] || ! git cat-file -e "$BEFORE^{commit}" 2>/dev/null; then out false "" "رُفض: لا يمكن التحقق من أن هذا الـpush أضاف الطلب"; fi
git diff --unified=0 "$BEFORE" "$AFTER" -- "$F" | grep -qxF "+$first" || out false "" "رُفض: الطلب $ID لم يُضَف في هذا الـpush (إعادة تشغيل أو طلب قديم)"
ts=$(date -u -d "${ID:0:4}-${ID:4:2}-${ID:6:2} ${ID:9:2}:${ID:11:2}" +%s 2>/dev/null) || out false "" "رُفض: تاريخ غير صالح $ID"
age=$(( (NOW-ts)/60 ))
[ $age -le 120 ] && [ $age -ge -10 ] || out false "" "رُفض: عمر الطلب $age دقيقة (المسموح 0–120). اكتب الوقت الحالي بتوقيت UTC"
n=$(gh api "repos/$GITHUB_REPOSITORY/actions/artifacts?name=empirex-prod-backup-$ID&per_page=1" --jq .total_count)
[ "$n" = 0 ] || out false "" "رُفض: الطلب $ID استُخدم من قبل"
out true "$ID" "طلب صالح لمرة واحدة: $ID (عمره $age دقيقة)"
