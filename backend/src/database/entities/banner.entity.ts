import {
  Column,
  CreateDateColumn,
  Entity,
  JoinColumn,
  ManyToOne,
  PrimaryGeneratedColumn,
} from 'typeorm';
import { ShopEntity } from './shop.entity';
import { DiscountCodeEntity } from './discount-code.entity';

export enum BannerType {
  SHOP = 'SHOP',
  DISCOUNT = 'DISCOUNT',
  IMAGE = 'IMAGE',
}

@Entity('banners')
export class BannerEntity {
  @PrimaryGeneratedColumn('uuid')
  id!: string;

  @Column({ length: 180 })
  title!: string;

  @Column({
    type: 'enum',
    enum: BannerType,
    default: BannerType.IMAGE,
  })
  type!: BannerType;

  @Column({ name: 'image_url', type: 'text' })
  imageUrl!: string;

  @Column({ name: 'shop_id', nullable: true })
  shopId?: string | null;

  @ManyToOne(() => ShopEntity, { nullable: true, onDelete: 'SET NULL' })
  @JoinColumn({ name: 'shop_id' })
  shop?: ShopEntity | null;

  @Column({ name: 'discount_code_id', nullable: true })
  discountCodeId?: string | null;

  @ManyToOne(() => DiscountCodeEntity, { nullable: true, onDelete: 'SET NULL' })
  @JoinColumn({ name: 'discount_code_id' })
  discountCode?: DiscountCodeEntity | null;

  @Column({ name: 'is_active', default: true })
  isActive!: boolean;

  @Column({ name: 'display_order', type: 'int', default: 0 })
  displayOrder!: number;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt!: Date;
}
