// ASKS Backend — Product service (Step 2 placeholder)
// Abhi koi asli logic nahi.

import { Injectable } from '@nestjs/common';

@Injectable()
export class ProductService {
  hello(): string {
    return 'hello from product module';
  }
}
