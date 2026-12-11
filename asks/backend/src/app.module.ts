// ASKS Backend — Root module (Step 2)
// Har naya module yahan 'imports' mein register hota hai.

import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { ShopModule } from './modules/shop/shop.module';
import { UserModule } from './modules/user/user.module';
import { CustomerModule } from './modules/customer/customer.module';
import { ProductModule } from './modules/product/product.module';
import { TransactionModule } from './modules/transaction/transaction.module';
import { PaymentModule } from './modules/payment/payment.module';

@Module({
  imports: [
    // .env file ko process.env mein load karta hai (DB settings ke liye)
    ConfigModule.forRoot({ isGlobal: true }),
    ShopModule,
    UserModule,
    CustomerModule,
    ProductModule,
    TransactionModule,
    PaymentModule,
  ],
})
export class AppModule {}
