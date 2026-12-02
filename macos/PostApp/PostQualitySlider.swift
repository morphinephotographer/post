import SwiftUI
import AppKit

struct PostQualitySlider:NSViewRepresentable {
    @Binding var value:Int
    @Environment(\.isEnabled) private var enabled
    func makeCoordinator()->Coordinator {Coordinator(value:$value)}
    func makeNSView(context:Context)->NSSlider {
        let slider=NSSlider()
        slider.cell=MatteQualitySliderCell()
        slider.minValue=1;slider.maxValue=100
        slider.isContinuous=true
        slider.target=context.coordinator
        slider.action=#selector(Coordinator.changed(_:))
        slider.setAccessibilityLabel(L("JPEG quality"))
        return slider
    }
    func updateNSView(_ slider:NSSlider,context:Context) {
        context.coordinator.value=$value
        slider.integerValue=value
        slider.isEnabled=enabled
        slider.toolTip="\(value)%"
        slider.needsDisplay=true
    }
    @MainActor final class Coordinator:NSObject {
        var value:Binding<Int>
        init(value:Binding<Int>) {self.value=value}
        @objc func changed(_ slider:NSSlider) {
            let next=min(100,max(1,Int(slider.doubleValue.rounded())))
            slider.integerValue=next
            if value.wrappedValue != next {value.wrappedValue=next}
        }
    }
}

struct PostParameterSlider:NSViewRepresentable {
    @Binding var value:Double
    var range:ClosedRange<Double>
    var label:String
    @Environment(\.isEnabled) private var enabled
    func makeCoordinator()->Coordinator {Coordinator(value:$value)}
    func makeNSView(context:Context)->NSSlider {
        let slider=NSSlider()
        slider.cell=MatteQualitySliderCell()
        slider.isContinuous=true
        slider.target=context.coordinator;slider.action=#selector(Coordinator.changed(_:))
        return slider
    }
    func updateNSView(_ slider:NSSlider,context:Context) {
        context.coordinator.value=$value
        slider.minValue=range.lowerBound;slider.maxValue=range.upperBound
        slider.doubleValue=value;slider.isEnabled=enabled
        slider.setAccessibilityLabel(label)
        slider.needsDisplay=true
    }
    @MainActor final class Coordinator:NSObject {
        var value:Binding<Double>
        init(value:Binding<Double>) {self.value=value}
        @objc func changed(_ slider:NSSlider) {
            let next=min(slider.maxValue,max(slider.minValue,slider.doubleValue))
            if value.wrappedValue != next {value.wrappedValue=next}
        }
    }
}

private final class MatteQualitySliderCell:NSSliderCell {
    override func drawBar(inside rect:NSRect,flipped:Bool) {
        let bar=NSRect(x:rect.minX,y:rect.midY-1.5,width:rect.width,height:3)
        NSColor(white:0.9,alpha:1).setFill()
        NSBezierPath(roundedRect:bar,xRadius:1.5,yRadius:1.5).fill()
        let end=min(bar.maxX,max(bar.minX,knobRect(flipped:flipped).midX))
        let filled=NSRect(x:bar.minX,y:bar.minY,width:end-bar.minX,height:bar.height)
        NSColor(white:0.15,alpha:isEnabled ? 1:0.35).setFill()
        NSBezierPath(roundedRect:filled,xRadius:1.5,yRadius:1.5).fill()
    }
    override func drawKnob(_ knobRect:NSRect) {
        let knob=NSRect(x:knobRect.midX-6,y:knobRect.midY-6,width:12,height:12)
        NSColor.black.withAlphaComponent(isEnabled ? 1:0.35).setFill()
        NSBezierPath(ovalIn:knob).fill()
    }
}
