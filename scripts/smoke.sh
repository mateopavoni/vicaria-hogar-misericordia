#!/usr/bin/env sh
set -eu

WEB_URL="${WEB_URL:-http://localhost:4201}"
API_URL="${API_URL:-http://localhost:5000}"

failed=0

check() {
  name="$1"
  url="$2"
  expected="$3"
  code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "$url" || true)"
  if [ "$code" = "$expected" ]; then
    echo "OK   $name -> $code ($url)"
  else
    echo "FAIL $name -> esperado $expected, obtenido ${code:-sin respuesta} ($url)"
    failed=1
  fi
}

check "frontend" "$WEB_URL/" "200"
check "api directa" "$API_URL/api/notifications" "401"
check "api via nginx" "$WEB_URL/api/notifications" "401"

if [ "$failed" -ne 0 ]; then
  echo "SMOKE FALLIDO"
  exit 1
fi

echo "SMOKE OK"
