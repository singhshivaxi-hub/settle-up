/** Response shapers – keep secrets (password hashes etc.) out of API payloads. */
import type { User } from '../db/schema';

export type PublicUser = Pick<User, 'id' | 'name' | 'email' | 'phone' | 'avatarColor' | 'defaultCurrency' | 'isGuest'>;

export function publicUser(u: User): PublicUser {
  return {
    id: u.id,
    name: u.name,
    email: u.email,
    phone: u.phone,
    avatarColor: u.avatarColor,
    defaultCurrency: u.defaultCurrency,
    isGuest: u.isGuest,
  };
}

const PALETTE = ['#00897B', '#5E35B1', '#E53935', '#FB8C00', '#3949AB', '#43A047', '#D81B60', '#6D4C41', '#00ACC1', '#7CB342'];
export const randomAvatarColor = () => PALETTE[Math.floor(Math.random() * PALETTE.length)];
