import * as crypto from 'crypto';

/**
 * Step 14: AES-256-GCM Encryption at Rest for sensitive payload fields.
 */
export class EncryptionUtil {
  private static readonly ALGORITHM = 'aes-256-gcm';

  static encrypt(plainText: string, keyHex: string): string {
    const key = Buffer.from(keyHex, 'hex');
    if (key.length !== 32) {
      throw new Error('ENCRYPTION_KEY_HEX must be a 64-character hex string (32 bytes)');
    }
    const iv = crypto.randomBytes(12);
    const cipher = crypto.createCipheriv(this.ALGORITHM, key, iv);
    const encrypted = Buffer.concat([cipher.update(plainText, 'utf8'), cipher.final()]);
    const authTag = cipher.getAuthTag();
    return `${iv.toString('hex')}:${authTag.toString('hex')}:${encrypted.toString('hex')}`;
  }

  static decrypt(cipherPayload: string, keyHex: string): string {
    const key = Buffer.from(keyHex, 'hex');
    const [ivHex, authTagHex, encryptedHex] = cipherPayload.split(':');
    const decipher = crypto.createDecipheriv(
      this.ALGORITHM,
      key,
      Buffer.from(ivHex, 'hex'),
    );
    decipher.setAuthTag(Buffer.from(authTagHex, 'hex'));
    const decrypted = Buffer.concat([
      decipher.update(Buffer.from(encryptedHex, 'hex')),
      decipher.final(),
    ]);
    return decrypted.toString('utf8');
  }
}
