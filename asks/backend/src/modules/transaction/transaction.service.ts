// ASKS Backend — Transaction service (Step 2 placeholder)
// Abhi koi asli logic nahi.

import { Injectable } from '@nestjs/common';

@Injectable()
export class TransactionService {
  hello(): string {
    return 'hello from transaction module';
  }
}
