import SwiftUI

extension View {
    /// Tablo ve liste gibi kaydırılabilir görünümleri kalan alana tam oturtur.
    ///
    /// SwiftUI tabloları, önerilen boyut belirtilmezse tüm satırları kadar
    /// yükseklik bildirir. Bu durum pencereyi ve bölünmüş görünümü içerikten
    /// daha uzun yapıp üst kısmın ekran dışına taşmasına yol açabildiği için
    /// görünüm, GeometryReader ile kesin bir boyut içinde tutulur.
    func flexibleTable() -> some View {
        GeometryReader { proxy in
            self.frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}
