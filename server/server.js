import { app, setup } from './app.js';
await setup();
app.listen(process.env.PORT ?? 3000, '0.0.0.0', () => console.log('Field Leads server running'));
