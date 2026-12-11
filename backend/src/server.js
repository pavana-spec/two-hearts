import { config } from './config.js';
import { createApp } from './app.js';

const app = createApp();
app.listen(config.port, () => {
  console.log(`API listening on http://localhost:${config.port}`);
  if (config.devAuthBypass) console.warn('DEV_AUTH_BYPASS is on: OTP is skipped. Never use this in production.');
});
