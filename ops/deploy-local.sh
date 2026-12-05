# Source after starting a fresh loopback validator.
ready=0
for _ in {1..100}; do
  kill -0 "$surf_pid"
  if curl -fsS --max-time 2 "$RIVALT_RPC_URL" -H 'content-type: application/json' \
    -d '{"jsonrpc":"2.0","method":"getHealth","id":1}' 2>/dev/null | grep -q '"ok"'; then ready=1; break; fi
  sleep 0.1
done
test "$ready" = 1
verify_fixture() {
  local role="$1" address="$2" binary="$3"
  # Read back the loaded executable from the live validator.
  solana program dump "$address" "$RIVALT_RUN_DIR/$role.so" --url "$RIVALT_RPC_URL"
  cmp "$binary" "$RIVALT_RUN_DIR/$role.so"
}
verify_fixture clearing CgLT2AgsUKz5jwJLrKw2FbjKpFAecbXM32Kxap4wBF8p "$RIVALT_V03_ELF"
if [[ ${RIVALT_V03_MAKERS:-0} == 1 || ${RIVALT_V03_LANES:-0} == 1 || ${RIVALT_V03_FILLS:-0} == 1 || ${RIVALT_V03_BACKSTOP_CAPITAL:-0} == 1 ]]; then
  verify_fixture maker-a HPmVAw5Yf9ocWzBV3ZSb6Zcw3356yPT85MGLaCcSdteU "${RIVALT_MAKER_A_ELF:?}"
  verify_fixture maker-b HneHb65qozCRW8rNBC9QL8L4mDDH1GThgbLsH3pDYYwe "${RIVALT_MAKER_B_ELF:?}"
fi
if [[ ${RIVALT_V03_ORACLE:-0} == 1 || ${RIVALT_V03_FILLS:-0} == 1 || ${RIVALT_V03_BACKSTOP_CAPITAL:-0} == 1 ]]; then
  verify_fixture timed-oracle AWqbTy4VD8rjA7YbinnbfxhcnvfrnmuscG1pNixtpUwJ "${RIVALT_V03_ORACLE_ELF:?}"
fi
