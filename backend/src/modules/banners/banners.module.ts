import {
  BadRequestException,
  Body,
  Controller,
  Delete,
  ForbiddenException,
  Get,
  Injectable,
  Module,
  NotFoundException,
  Param,
  Patch,
  Post,
  UseGuards,
} from '@nestjs/common';
import { InjectRepository, TypeOrmModule } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { CurrentUser, JwtAuthGuard } from '../../common/auth.guards';
import {
  BannerEntity,
  BannerType,
  DiscountCodeEntity,
  ShopEntity,
  UserEntity,
  UserRole,
} from '../../database/entities';

@Injectable()
export class BannersService {
  constructor(
    @InjectRepository(BannerEntity)
    private readonly bannerRepo: Repository<BannerEntity>,
    @InjectRepository(ShopEntity)
    private readonly shopRepo: Repository<ShopEntity>,
    @InjectRepository(DiscountCodeEntity)
    private readonly discountRepo: Repository<DiscountCodeEntity>,
  ) {}

  async findAllAdmin(adminUser: UserEntity) {
    if (adminUser.role !== UserRole.ADMIN) {
      throw new ForbiddenException('Chỉ Admin mới có quyền quản lý banner');
    }
    return this.bannerRepo.find({
      relations: ['shop', 'discountCode'],
      order: { displayOrder: 'ASC', createdAt: 'DESC' },
    });
  }

  async findActive() {
    const banners = await this.bannerRepo.find({
      where: { isActive: true },
      relations: ['shop', 'discountCode'],
      order: { displayOrder: 'ASC', createdAt: 'DESC' },
    });

    const now = new Date();
    // Lọc các banner hợp lệ:
    // - Với Banner SHOP: Quán phải còn active
    // - Với Banner DISCOUNT: Mã giảm giá phải còn active và chưa hết hạn
    // - Với Banner IMAGE: Luôn hợp lệ
    return banners.filter((b) => {
      if (b.type === BannerType.SHOP) {
        return b.shop != null && b.shop.isActive;
      }
      if (b.type === BannerType.DISCOUNT) {
        if (!b.discountCode || !b.discountCode.isActive) return false;
        return (
          new Date(b.discountCode.startAt) <= now &&
          new Date(b.discountCode.endAt) >= now
        );
      }
      return true;
    });
  }

  async createBanner(
    adminUser: UserEntity,
    dto: {
      type: BannerType;
      title?: string;
      imageUrl?: string;
      shopId?: string;
      discountCodeId?: string;
      displayOrder?: number;
    },
  ) {
    if (adminUser.role !== UserRole.ADMIN) {
      throw new ForbiddenException('Chỉ Admin mới có quyền thêm banner');
    }

    let shop: ShopEntity | null = null;
    let discountCode: DiscountCodeEntity | null = null;
    let finalTitle = (dto.title ?? '').trim();
    let finalImageUrl = (dto.imageUrl ?? '').trim();

    if (dto.type === BannerType.SHOP) {
      if (!dto.shopId) {
        throw new BadRequestException('Vui lòng chọn quán cho banner');
      }
      shop = await this.shopRepo.findOne({ where: { id: dto.shopId } });
      if (!shop) {
        throw new NotFoundException('Không tìm thấy quán');
      }
      if (!finalTitle) {
        finalTitle = shop.name;
      }
      if (!finalImageUrl) {
        finalImageUrl = shop.coverUrl || 'https://images.unsplash.com/photo-1585747860715-2ba37e788b70?w=1000&q=80';
      }
    } else if (dto.type === BannerType.DISCOUNT) {
      if (!dto.discountCodeId) {
        throw new BadRequestException('Vui lòng chọn mã giảm giá cho banner');
      }
      discountCode = await this.discountRepo.findOne({
        where: { id: dto.discountCodeId },
      });
      if (!discountCode) {
        throw new NotFoundException('Không tìm thấy mã giảm giá');
      }
      if (!finalTitle) {
        finalTitle = discountCode.name;
      }
      // Discount banners are rendered from their coupon data in the app and
      // intentionally do not use a photo banner image.
      finalImageUrl = '';
    } else if (dto.type === BannerType.IMAGE) {
      if (!finalImageUrl) {
        throw new BadRequestException('Vui lòng nhập đường dẫn hình ảnh cho banner');
      }
      if (!finalTitle) {
        finalTitle = 'Banner quảng cáo';
      }
    } else {
      throw new BadRequestException('Loại banner không hợp lệ');
    }

    const banner = this.bannerRepo.create({
      title: finalTitle,
      type: dto.type,
      imageUrl: finalImageUrl,
      shopId: shop ? shop.id : null,
      discountCodeId: discountCode ? discountCode.id : null,
      displayOrder: dto.displayOrder ?? 0,
      isActive: true,
    });

    return this.bannerRepo.save(banner);
  }

  async toggleActive(adminUser: UserEntity, id: string) {
    if (adminUser.role !== UserRole.ADMIN) {
      throw new ForbiddenException('Chỉ Admin mới có quyền chỉnh sửa banner');
    }
    const banner = await this.bannerRepo.findOne({ where: { id } });
    if (!banner) {
      throw new NotFoundException('Không tìm thấy banner');
    }
    banner.isActive = !banner.isActive;
    return this.bannerRepo.save(banner);
  }

  async updateBanner(
    adminUser: UserEntity,
    id: string,
    dto: {
      title?: string;
      imageUrl?: string;
      shopId?: string;
      discountCodeId?: string;
    },
  ) {
    if (adminUser.role !== UserRole.ADMIN) {
      throw new ForbiddenException('Chỉ Admin mới có quyền chỉnh sửa banner');
    }
    const banner = await this.bannerRepo.findOne({ where: { id } });
    if (!banner) throw new NotFoundException('Không tìm thấy banner');

    const title = dto.title?.trim();
    if (title) banner.title = title;

    if (banner.type === BannerType.IMAGE && dto.imageUrl !== undefined) {
      const imageUrl = dto.imageUrl.trim();
      if (!imageUrl) {
        throw new BadRequestException('Vui lòng chọn hoặc nhập URL ảnh banner');
      }
      banner.imageUrl = imageUrl;
    } else if (banner.type === BannerType.SHOP && dto.shopId) {
      const shop = await this.shopRepo.findOne({
        where: { id: dto.shopId, isActive: true },
      });
      if (!shop) throw new NotFoundException('Không tìm thấy quán đang hoạt động');
      banner.shopId = shop.id;
      banner.imageUrl = shop.coverUrl || banner.imageUrl;
    } else if (banner.type === BannerType.DISCOUNT && dto.discountCodeId) {
      const discount = await this.discountRepo.findOne({
        where: { id: dto.discountCodeId },
      });
      if (!discount) throw new NotFoundException('Không tìm thấy mã giảm giá');
      banner.discountCodeId = discount.id;
      banner.imageUrl = '';
      if (!title) banner.title = discount.name;
    }

    await this.bannerRepo.save(banner);
    return this.bannerRepo.findOne({
      where: { id },
      relations: ['shop', 'discountCode'],
    });
  }

  async deleteBanner(adminUser: UserEntity, id: string) {
    if (adminUser.role !== UserRole.ADMIN) {
      throw new ForbiddenException('Chỉ Admin mới có quyền xoá banner');
    }
    const banner = await this.bannerRepo.findOne({ where: { id } });
    if (!banner) {
      throw new NotFoundException('Không tìm thấy banner');
    }
    await this.bannerRepo.delete(id);
    return { success: true, id };
  }
}

@Controller('banners')
export class BannersController {
  constructor(private readonly bannersService: BannersService) {}

  @Get('active')
  findActive() {
    return this.bannersService.findActive();
  }

  @Get('admin')
  @UseGuards(JwtAuthGuard)
  findAllAdmin(@CurrentUser() user: UserEntity) {
    return this.bannersService.findAllAdmin(user);
  }

  @Post('admin')
  @UseGuards(JwtAuthGuard)
  createBanner(
    @CurrentUser() user: UserEntity,
    @Body()
    dto: {
      type: BannerType;
      title?: string;
      imageUrl?: string;
      shopId?: string;
      discountCodeId?: string;
      displayOrder?: number;
    },
  ) {
    return this.bannersService.createBanner(user, dto);
  }

  @Patch('admin/:id/toggle')
  @UseGuards(JwtAuthGuard)
  toggleActive(
    @CurrentUser() user: UserEntity,
    @Param('id') id: string,
  ) {
    return this.bannersService.toggleActive(user, id);
  }

  @Patch('admin/:id')
  @UseGuards(JwtAuthGuard)
  updateBanner(
    @CurrentUser() user: UserEntity,
    @Param('id') id: string,
    @Body()
    dto: {
      title?: string;
      imageUrl?: string;
      shopId?: string;
      discountCodeId?: string;
    },
  ) {
    return this.bannersService.updateBanner(user, id, dto);
  }

  @Delete('admin/:id')
  @UseGuards(JwtAuthGuard)
  deleteBanner(
    @CurrentUser() user: UserEntity,
    @Param('id') id: string,
  ) {
    return this.bannersService.deleteBanner(user, id);
  }
}

@Module({
  imports: [
    TypeOrmModule.forFeature([BannerEntity, ShopEntity, DiscountCodeEntity]),
  ],
  providers: [BannersService],
  controllers: [BannersController],
  exports: [BannersService],
})
export class BannersModule {}
