// ASKS Backend — Shop controller (Step 2 placeholder)
// Sirf ek test route hai. Asli routes baad ke steps mein aayenge.

import { Controller, Get } from '@nestjs/common';
import { ShopService } from './shop.service';

@Controller('shop')
export class ShopController {
  constructor(private readonly shopService: ShopService) {}

  @Get()
  hello() {
    return this.shopService.hello();
  }
}
