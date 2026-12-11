// ASKS Backend — Customer service (Step 2 placeholder)
// Abhi koi asli logic nahi.

import { Injectable } from '@nestjs/common';

@Injectable()
export class CustomerService {
  hello(): string {
    return 'hello from customer module';
  }
}
