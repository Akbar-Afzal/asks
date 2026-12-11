// ASKS Backend — Transaction controller (Step 2 placeholder)
// Sirf ek test route hai. Asli routes baad ke steps mein aayenge.

import { Controller, Get } from '@nestjs/common';
import { TransactionService } from './transaction.service';

@Controller('transaction')
export class TransactionController {
  constructor(private readonly transactionService: TransactionService) {}

  @Get()
  hello() {
    return this.transactionService.hello();
  }
}
