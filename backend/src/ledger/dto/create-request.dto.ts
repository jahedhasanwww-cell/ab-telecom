import { IsString, IsInt, Min, IsOptional, MaxLength } from 'class-validator';

export class CreateTransferRequestDto {
  @IsString()
  @MaxLength(128)
  idempotencyKey: string;

  @IsString()
  @MaxLength(120)
  recipientName: string;

  @IsString()
  @MaxLength(30)
  recipientPhone: string;

  /** Amount in minor units (paisa). Example: 50000 = ৳500.00 */
  @IsInt()
  @Min(100)
  amountMinor: number;

  @IsOptional()
  @IsString()
  @MaxLength(250)
  note?: string;
}

export class SandboxTopupDto {
  @IsString()
  @MaxLength(128)
  idempotencyKey: string;

  @IsInt()
  @Min(100)
  amountMinor: number;

  /** Step 11: Stripe test card last4 (e.g., 4242) */
  @IsString()
  cardNumber: string;
}
