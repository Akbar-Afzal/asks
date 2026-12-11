// ASKS Backend — Entry point (Step 2)
// Yahin se server shuru hota hai.

import { NestFactory } from '@nestjs/core';
import { AppModule } from './app.module';

async function bootstrap() {
  const app = await NestFactory.create(AppModule);
  const port = process.env.PORT || 3000;
  await app.listen(port);
  console.log(`ASKS backend running on http://localhost:${port}`);
}

bootstrap();
