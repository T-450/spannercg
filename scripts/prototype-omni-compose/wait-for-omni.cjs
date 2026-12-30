// PROTOTYPE - poll Omni's gRPC health check. `spannercg setup` retries only
// NOT_SERVING, not a refused connection, so a cold start needs this first.
const { checkOmniHealth } = require('/app/dist/db/spanner-client');

(async () => {
  const started = Date.now();
  let last;
  while (Date.now() - started < 180_000) {
    last = await checkOmniHealth('127.0.0.1:15000', 2_000);
    if (last.ok) {
      console.log(`Omni SERVING after ${Math.round((Date.now() - started) / 1000)}s`);
      process.exit(0);
    }
    await new Promise((r) => setTimeout(r, 1_000));
  }
  console.error('Omni not ready after 180s:', last && last.message);
  process.exit(1);
})();
