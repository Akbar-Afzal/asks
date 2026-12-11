// ASKS Backend — User controller (Step 2 placeholder)
// Sirf ek test route hai. Asli routes baad ke steps mein aayenge.

import { Controller, Get } from '@nestjs/common';
import { UserService } from './user.service';

@Controller('user')
export class UserController {
  constructor(private readonly userService: UserService) {}

  @Get()
  hello() {
    return this.userService.hello();
  }
}
