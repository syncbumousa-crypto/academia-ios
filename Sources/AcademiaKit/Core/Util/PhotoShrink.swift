import UIKit

/// تصغيرُ الصور قبل رفعها
enum PhotoShrink {
    /// الصورة ≤ ١ م.ب كما يشترط الخادم
    static func shrink(_ img: UIImage, side: CGFloat, quality: CGFloat) -> Data? {
        let scale = min(1, side / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        let fmt = UIGraphicsImageRendererFormat.default(); fmt.scale = 1
        let out = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return out.jpegData(compressionQuality: quality)
    }

    static func shrink(_ img: UIImage) -> Data? {
        let side: CGFloat = 512
        let scale = min(1, side / max(img.size.width, img.size.height))
        let size = CGSize(width: img.size.width * scale, height: img.size.height * scale)
        // مقياس ١: ٥١٢ بكسلًا فعلًا (المقياس الافتراضي ٣× يضاعف الحجم ويقارب حدّ الخادم)
        let fmt = UIGraphicsImageRendererFormat.default()
        fmt.scale = 1
        let out = UIGraphicsImageRenderer(size: size, format: fmt).image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        return out.jpegData(compressionQuality: 0.82)
    }
}
