import Charts
import SwiftUI

/// Grafikte çizilen tek bir seri.
struct ChartSeries: Identifiable {
    let id: String
    let name: String
    let color: Color
    let samples: [MetricSample]
}

/// Zamana bağlı çizgi grafik (son örnekleme geçmişi).
struct TimeSeriesChart: View {
    let series: [ChartSeries]
    /// Sabit dikey aralık (örn. 0...1). Verilmezse en büyük değere göre ölçeklenir.
    var yDomain: ClosedRange<Double>?
    var valueLabel: (Double) -> String
    var height: CGFloat = 110
    /// X ekseninde gösterilecek yaklaşık etiket sayısı.
    var xAxisLabelCount: Int = 3

    init(
        series: [ChartSeries],
        yDomain: ClosedRange<Double>? = nil,
        height: CGFloat = 110,
        xAxisLabelCount: Int = 3,
        valueLabel: @escaping (Double) -> String = { Format.percent($0) }
    ) {
        self.series = series
        self.yDomain = yDomain
        self.height = height
        self.xAxisLabelCount = xAxisLabelCount
        self.valueLabel = valueLabel
    }

    private var resolvedDomain: ClosedRange<Double> {
        if let yDomain { return yDomain }
        let maximum = series.flatMap(\.samples).map(\.value).max() ?? 0
        return 0...max(maximum * 1.15, 1)
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            if series.count > 1 {
                legend
            }

            Chart {
                ForEach(series) { series in
                    ForEach(series.samples) { sample in
                        // Seri boyutu açıkça verilmezse Swift Charts tüm çizgileri
                        // tek seri sayıp aynı rengi kullanır.
                        AreaMark(
                            x: .value("Zaman", sample.date),
                            y: .value("Değer", sample.value),
                            series: .value("Seri", series.name)
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(
                            .linearGradient(
                                colors: [series.color.opacity(0.24), series.color.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )

                        LineMark(
                            x: .value("Zaman", sample.date),
                            y: .value("Değer", sample.value),
                            series: .value("Seri", series.name)
                        )
                        .interpolationMethod(.monotone)
                        .foregroundStyle(series.color)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    }
                }
            }
            .chartYScale(domain: resolvedDomain)
            .chartLegend(.hidden)
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: xAxisLabelCount)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                    AxisValueLabel {
                        if let date = value.as(Date.self) {
                            Text(Format.clockTime(date))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                    AxisValueLabel {
                        if let number = value.as(Double.self) {
                            Text(valueLabel(number))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .frame(height: height)
            .accessibilityHidden(true)
        }
    }

    /// Birden fazla seri varsa çizgilerin hangi veriye ait olduğunu gösteren kısa açıklama.
    private var legend: some View {
        HStack(spacing: 14) {
            ForEach(series) { series in
                HStack(spacing: 5) {
                    Capsule()
                        .fill(series.color)
                        .frame(width: 14, height: 4)
                    Text(series.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
