// ASKS Backend — Payment controller (Step 2 placeholder)
// Sirf ek test route hai. Asli routes baad ke steps mein aayenge.

import { Controller, Get } from '@nestjs/common';
import { PaymentService } from './payment.service';

@Controller('payment')
export class PaymentController {
  constructor(private readonly paymentService: PaymentService) {}

  @Get()
  hello() {
    return this.paymentService.hello();
  }
}
