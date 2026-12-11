// ASKS Backend — Product controller (Step 2 placeholder)
// Sirf ek test route hai. Asli routes baad ke steps mein aayenge.

import { Controller, Get } from '@nestjs/common';
import { ProductService } from './product.service';

@Controller('product')
export class ProductController {
  constructor(private readonly productService: ProductService) {}

  @Get()
  hello() {
    return this.productService.hello();
  }
}
