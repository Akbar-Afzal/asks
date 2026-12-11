// ASKS Backend — User service (Step 2 placeholder)
// Abhi koi asli logic nahi.

import { Injectable } from '@nestjs/common';

@Injectable()
export class UserService {
  hello(): string {
    return 'hello from user module';
  }
}
