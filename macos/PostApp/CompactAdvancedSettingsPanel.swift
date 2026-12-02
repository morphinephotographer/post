import SwiftUI
import PostEngine

struct CompactAdvancedSettingsPanel:View {
    @EnvironmentObject var model:AppModel
    @State private var showingSave=false
    @State private var presetName=""
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            group(L("Presets")) {
                HStack(spacing:8) {
                    PostSettingMenu(title:L("Preset"),selection:Binding(get:{model.workspace.defaults.selectedPreset},set:model.applyPreset),choices:[PostSettingChoice<UUID?>(value:nil,title:L("Custom settings"))]+model.workspace.defaults.presets.map {.init(value:Optional($0.id),title:$0.name)})
                    Button {showingSave=true} label: {
                        Image(systemName:"plus").font(.system(size:12,weight:.medium))
                            .frame(width:30,height:30).background(Color(white:0.955),in:RoundedRectangle(cornerRadius:10))
                    }.buttonStyle(.plain).accessibilityLabel(L("Save preset")).help(L("Save current settings as a preset"))
                }
            }
            separator
            group(L("Geometry")) {
                Toggle(L("Upscale small photos"),isOn:model.binding(\.upscale))
                    .help(L("Width means output width, not long edge. Smaller originals stay smaller unless upscaling is enabled."))
                if model.settings.composition == .crop {
                    parameter(L("Crop horizontal"),value:model.binding(\.anchorX),range:0...1)
                    parameter(L("Crop vertical"),value:model.binding(\.anchorY),range:0...1)
                }
                ColorPicker(L("Background"),selection:Binding(get:{Color(red:model.settings.background.r,green:model.settings.background.g,blue:model.settings.background.b)},set:{color in
                    guard let c=NSColor(color).usingColorSpace(.sRGB) else {return}
                    var s=model.settings;s.background=RGBColor(r:c.redComponent,g:c.greenComponent,b:c.blueComponent);model.commit(s)
                }),supportsOpacity:false).help(L("Background for borders and transparent pixels"))
            }
            separator
            group(L("Sharpening")) {
                Toggle(L("Output sharpening"),isOn:Binding(get:{model.settings.sharpenAmount>0},set:{var s=model.settings;s.sharpenAmount=$0 ? 0.25:0;model.commit(s)}))
                if model.settings.sharpenAmount>0 {
                    parameter(L("Amount"),value:model.binding(\.sharpenAmount),range:0...1)
                    parameter(L("Radius · px"),value:model.binding(\.sharpenRadius),range:0.5...2)
                    parameter(L("Threshold"),value:model.binding(\.sharpenThreshold),range:0...0.1,precision:3)
                }
            }
            separator
            group(L("Color & resizing")) {
                row(L("Missing ICC")) {
                    PostSettingMenu(title:L("Missing ICC"),selection:model.binding(\.missingProfile),choices:[.init(value:.assumeSRGB,title:L("Assume sRGB"),detail:L("Warn if the profile is missing")),.init(value:.reject,title:L("Stop export"))])
                }
                row("Lanczos3") {
                    PostSettingMenu(title:L("Resize domain"),selection:model.binding(\.domain),choices:[.init(value:.linear,title:L("Linear light")),.init(value:.encoded,title:L("Encoded light"),detail:L("Experimental"))])
                }
            }
            separator
            group("JPEG") {
                Toggle(L("Dithering"),isOn:model.binding(\.dither))
                    .help(L("Repeatable noise of ±0.5 levels before 8-bit quantization"))
                if model.settings.dither {
                    row(L("Seed")) {
                        TextField("UInt64",text:Binding(get:{model.seedDraft ?? String(model.settings.seed)},set:model.updateSeed))
                            .textFieldStyle(.plain).font(.system(size:12).monospacedDigit())
                            .padding(.horizontal,12).frame(height:30)
                            .background(Color(white:0.955),in:RoundedRectangle(cornerRadius:10))
                            .accessibilityLabel(L("Dithering seed"))
                    }
                    if model.invalidDraft {
                        Text(L("Enter an integer from 0 to 18446744073709551615."))
                            .font(.system(size:10)).foregroundStyle(.red).fixedSize(horizontal:false,vertical:true)
                    }
                }
                Text(L("4:4:4 · sRGB ICC · private metadata removed"))
                    .font(.system(size:10)).foregroundStyle(.secondary)
            }
            separator
            DisclosureGroup(L("Processing details")) {
                VStack(alignment:.leading,spacing:6) {
                    Text(L("Embedded ICC profiles are converted to sRGB. Invalid profiles stop export; HDR is unsupported."))
                    Text(L("Float32 processing and Lanczos3 resizing. Linear light preserves brightness when mixing pixels; encoded light can darken edges. SDR values are limited before 8-bit JPEG quantization."))
                    Text(L("Sharpening uses luminance Gaussian unsharp after resizing, limited to ±0.03. Radius is in output pixels. Genre presets have not been calibrated."))
                    Text(L("libjpeg-turbo 3.2.1. Quality is an encoder scale, not a Photoshop equivalent or an Instagram quality guarantee. Metadata policy is fixed: remove private data and EXIF, preserve output ICC."))
                    Text(L("Up to 102 MP · serial processing · local only. Large-image memory acceptance remains open; PSD, genre presets and exact pixel comparison are not verified."))
                }.font(.system(size:10)).foregroundStyle(.secondary)
                    .fixedSize(horizontal:false,vertical:true).padding(.top,5)
            }.font(.system(size:12)).tint(.black)
        }
        .font(.system(size:12)).toggleStyle(.switch).controlSize(.small)
        .padding(14).frame(maxWidth:.infinity,alignment:.leading)
        .background(.white,in:RoundedRectangle(cornerRadius:24))
        .alert(L("Save preset"),isPresented:$showingSave) {
            TextField(L("Name"),text:$presetName)
            Button(L("Save")) {model.savePreset(presetName);presetName=""}
                .disabled(presetName.trimmingCharacters(in:.whitespaces).isEmpty)
            Button(L("Cancel"),role:.cancel) {}
        }
    }
    private var separator:some View {Rectangle().fill(Color.black.opacity(0.045)).frame(height:1)}
    private func group<Content:View>(_ title:String,@ViewBuilder content:()->Content)->some View {
        VStack(alignment:.leading,spacing:7) {
            Text(title).font(.system(size:14,weight:.medium)).foregroundStyle(Color(white:0.18))
            content()
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func row<Content:View>(_ title:String,@ViewBuilder content:()->Content)->some View {
        HStack(spacing:12) {
            Text(title).foregroundStyle(Color(white:0.26)).frame(width:106,alignment:.leading)
            content().frame(maxWidth:.infinity,alignment:.leading)
        }.frame(minHeight:30)
    }
    private func parameter(_ title:String,value:Binding<Double>,range:ClosedRange<Double>,precision:Int=2)->some View {
        row(title) {
            HStack(spacing:8) {
                PostParameterSlider(value:value,range:range,label:title)
                Text(value.wrappedValue.formatted(.number.precision(.fractionLength(precision))))
                    .font(.system(size:11)).monospacedDigit().frame(width:36,alignment:.trailing)
            }
        }
    }
}
