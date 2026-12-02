import SwiftUI
import PostEngine
import PostWorkspace

struct SettingsControls: View {
    @EnvironmentObject var model:AppModel
    var pro:Bool
    var advancedOnly=false
    @State private var presetName=""
    @State private var showingSave=false
    var body: some View {
        VStack(alignment:.leading,spacing:20) {
            section("НАСТРОЙКИ") {
                PostSettingMenu(title:"Пресет",selection:Binding(get:{model.workspace.defaults.selectedPreset},set:model.applyPreset),choices:[PostSettingChoice<UUID?>(value:nil,title:L("Custom settings"))]+model.workspace.defaults.presets.map {.init(value:Optional($0.id),title:$0.name)})
                Button("Сохранить пресет…"){showingSave=true}.font(.caption).buttonStyle(.borderless)
            }
            section("РАЗМЕР") {
                if !advancedOnly {
                Picker("Ширина результата",selection:model.binding(\.width)) {
                    Text("1080 px · Standard").tag(1080)
                    Text("1440 px · HQ").tag(1440)
                    Text("3072 px · эксперимент").tag(3072)
                }.labelsHidden()
                if model.settings.width==3072 {note("3072 — эксперимент. Преимущество после загрузки не проверено.")}
                }
                if pro {Toggle("Увеличивать маленькие фото",isOn:model.binding(\.upscale)).font(.caption);note("Ширина результата, не длинная сторона. Без увеличения размер ограничен исходником.")}
            }
            section("КОМПОЗИЦИЯ") {
                if !advancedOnly {
                Picker("Композиция",selection:model.binding(\.composition)) {Text("Как в оригинале").tag(Composition.preserve);Text("Кадрировать").tag(Composition.crop);Text("Добавить поля").tag(Composition.pad)}.labelsHidden()
                if model.settings.composition != .preserve {
                    Picker("Пропорции",selection:model.binding(\.ratio)){ForEach(PhotoRatio.allCases,id:\.self){Text($0.rawValue).tag($0)}}
                }
                }
                if model.settings.composition == .crop {
                    slider("Кадр по горизонтали",value:model.binding(\.anchorX),range:0...1)
                    slider("Кадр по вертикали",value:model.binding(\.anchorY),range:0...1)
                    note("0 — левый/верхний край, 1 — правый/нижний. Положение сохраняется в настройках; проверьте кадр каждого снимка.")
                }
                if pro || model.settings.composition == .pad {
                    ColorPicker("Фон / прозрачность",selection:Binding(get:{Color(red:model.settings.background.r,green:model.settings.background.g,blue:model.settings.background.b)},set:{color in guard let c=NSColor(color).usingColorSpace(.sRGB) else{return};var s=model.settings;s.background=RGBColor(r:c.redComponent,g:c.greenComponent,b:c.blueComponent);model.commit(s)}),supportsOpacity:false).font(.caption)
                }
            }
            section("ВЫХОДНАЯ РЕЗКОСТЬ") {
                if !advancedOnly {Toggle("Применить резкость",isOn:Binding(get:{model.settings.sharpenAmount>0},set:{var s=model.settings;s.sharpenAmount=$0 ? 0.25:0;model.commit(s)})).font(.callout)}
                if model.settings.sharpenAmount>0 {
                    slider("Сила",value:model.binding(\.sharpenAmount),range:0...1)
                    if pro {slider("Радиус · пиксели результата",value:model.binding(\.sharpenRadius),range:0.5...2);slider("Порог яркости",value:model.binding(\.sharpenThreshold),range:0...0.1)}
                }
                if pro {note("После изменения размера: Gaussian unsharp по яркости, ограничение поправки ±0,03. Жанровая калибровка не выполнена.")}
            }
            if pro {
                section("ЦВЕТ И ПЕРЕСЧЁТ") {
                    PostSettingMenu(title:"Без ICC",selection:model.binding(\.missingProfile),choices:[.init(value:.assumeSRGB,title:"Считать sRGB",detail:"Предупредить об отсутствии ICC"),.init(value:.reject,title:"Остановить экспорт")])
                    note("Встроенный ICC преобразуется в sRGB, а не заменяется меткой. Некорректный ICC останавливает обработку. HDR не поддерживается.")
                    PostSettingMenu(title:"Lanczos3",selection:model.binding(\.domain),choices:[.init(value:.linear,title:"Линейный свет"),.init(value:.encoded,title:"Кодированный свет",detail:"Исследовательский режим")])
                    note("Float32 до финального квантования. Линейный свет сохраняет физическую яркость при смешивании; кодированный может давать более тёмные границы. Выход за SDR-диапазон ограничивается перед 8-битным JPEG.")
                }
                section("JPEG") {
                    if !advancedOnly {
                    HStack {Text("Качество");Spacer();Text("\(model.settings.quality)%").monospacedDigit()}.font(.caption)
                    PostQualitySlider(value:model.binding(\.quality)).accessibilityLabel("Качество JPEG")
                    }
                    note("libjpeg-turbo 3.2.1 · 4:4:4 · sRGB ICC. 99% — исходная гипотеза; это не шкала Photoshop и не гарантия качества Instagram.")
                    Toggle("Детерминированный dithering",isOn:model.binding(\.dither)).font(.caption)
                    if model.settings.dither {
                        TextField("Seed UInt64",text:Binding(get:{model.seedDraft ?? String(model.settings.seed)},set:model.updateSeed)).font(.caption.monospaced())
                        if model.invalidDraft {Text("Введите целое от 0 до 18446744073709551615").font(.caption2).foregroundStyle(Color.accent)}
                    }
                    note("Шум ±0,5 уровня перед квантованием; повторяемый seed. Политика метаданных фиксирована: удалить личные данные и EXIF, сохранить выходной ICC.")
                }
                section("СТАТУС ВЕРСИИ") {
                    note("До 102 Мп · один экспорт за раз. PSD, жанровые пресеты и точный пиксельный просмотр ещё не проверены. Сеть не используется.")
                }
            } else {
                HStack(spacing:5){Image(systemName:"slider.horizontal.3");Text("Расширенные параметры — в Pro")}.font(.system(size:10)).foregroundStyle(.tertiary)
            }
        }
        .alert("Сохранить пресет",isPresented:$showingSave){TextField("Название",text:$presetName);Button("Сохранить"){model.savePreset(presetName);presetName=""};Button("Отмена",role:.cancel){}}
    }
    private func section<Content:View>(_ title:String,@ViewBuilder content:()->Content)->some View {
        VStack(alignment:.leading,spacing:12){Text(title).font(.system(size:14,weight:.medium)).foregroundStyle(.primary);content()}.frame(maxWidth:.infinity,alignment:.leading).padding(16).background(.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:18)).overlay(RoundedRectangle(cornerRadius:18).stroke(.primary.opacity(0.05),lineWidth:0.5))
    }
    private func note(_ text:String)->some View{Text(text).font(.system(size:10)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
    private func slider(_ title:String,value:Binding<Double>,range:ClosedRange<Double>)->some View {
        VStack(alignment:.leading,spacing:3){HStack{Text(title);Spacer();Text(value.wrappedValue.formatted(.number.precision(.fractionLength(2)))).monospacedDigit()}.font(.system(size:10)).foregroundStyle(.secondary);Slider(value:value,in:range).accessibilityLabel(title)}
    }
}
// Shared title position and controls for every app-owned window/page.
struct PostWindowHeader:View {
    var title:String
    var back:(()->Void)? = nil
    var body:some View {
        HStack {
            if let back {
                Button(action:back) {Label(L("Back"),systemImage:"chevron.left").font(.system(size:13,weight:.regular)).padding(.horizontal,14).frame(height:42)}.buttonStyle(.plain)
                    .background(.white,in:Capsule()).shadow(color:.black.opacity(0.12),radius:14,y:9)
            } else {
                NativeWindowControls().frame(width:30,height:30).padding(6).background(.white,in:Capsule()).shadow(color:.black.opacity(0.12),radius:14,y:9)
            }
            Spacer(minLength:12)
            Group {
                if title == "post." {
                    PostBrandWordmark()
                } else {
                    Text(title).font(.system(size:13,weight:.regular))
                        .foregroundStyle(Color(white:0.26))
                        .padding(.horizontal,16).frame(minWidth:84,maxWidth:(title == L("Queue") || title == L("Settings")) ? (AppLanguage.current == "en" ? 84:112):nil,minHeight:42,maxHeight:42)
                        .background(.white,in:Capsule())
                        .shadow(color:.black.opacity(0.12),radius:14,y:9)
                }
            }.lineLimit(1).allowsHitTesting(false)
        }.frame(height:42).background {WindowDragHandle().padding(.leading,back == nil ? 42:84)}.padding(.horizontal,24).padding(.top,24)
            .background {WindowDragHandle().frame(height:24).frame(maxHeight:.infinity,alignment:.top)}
    }
}

struct PostSecondaryWindow<Content:View>:View {
    var title:String
    @ViewBuilder var content:()->Content
    var body:some View {
        VStack(spacing:0) {
            PostWindowHeader(title:title)
            content().frame(maxWidth:.infinity,maxHeight:.infinity)
        }.frame(width:440,height:470).foregroundStyle(Color(white:0.08))
            .background(LinearGradient(colors:[.white,Color(white:0.94)],startPoint:.topLeading,endPoint:.bottomTrailing))
            .clipShape(RoundedRectangle(cornerRadius:48)).preferredColorScheme(.light)
            .background(CompactWindowHost(simple:true)).tint(.black)
    }
}

/// Opaque app-styled selection surface; no material or glass effects.
struct PostSettingChoice<Value:Hashable>:Identifiable {
    var value:Value
    var title:String
    var detail:String? = nil
    var id:Value {value}
}
struct PostSettingMenu<Value:Hashable>:View {
    var title:String
    @Binding var selection:Value
    var choices:[PostSettingChoice<Value>]
    @State private var expanded=false
    var body:some View {
        Button {expanded.toggle()} label: {
            HStack(spacing:8) {
                Text(choices.first(where:{$0.value == selection})?.title ?? L("Choose…")).lineLimit(1)
                Spacer(minLength:4)
                Image(systemName:"chevron.down").font(.system(size:10,weight:.medium)).foregroundStyle(.secondary)
            }.font(.system(size:12,weight:.regular)).padding(.horizontal,12).frame(height:30)
                .background(Color(white:0.955),in:RoundedRectangle(cornerRadius:10))
                .overlay(RoundedRectangle(cornerRadius:10).stroke(Color.black.opacity(0.035),lineWidth:1))
                .contentShape(RoundedRectangle(cornerRadius:10))
        }.buttonStyle(.plain).accessibilityLabel(title)
            .accessibilityValue(choices.first(where:{$0.value == selection})?.title ?? "")
            .popover(isPresented:$expanded,arrowEdge:.bottom) {
                VStack(alignment:.leading,spacing:5) {
                    Text(title).font(.system(size:12,weight:.regular)).foregroundStyle(.secondary).padding(.horizontal,10).padding(.vertical,6)
                    ForEach(choices) {choice in
                        Button {selection=choice.value;expanded=false} label: {
                            HStack(spacing:12) {
                                VStack(alignment:.leading,spacing:3) {
                                    Text(choice.title).font(.system(size:13,weight:.regular)).fixedSize(horizontal:false,vertical:true)
                                    if let detail=choice.detail {Text(detail).font(.system(size:11)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
                                }
                                Spacer(minLength:12)
                                Image(systemName:"checkmark").font(.system(size:11,weight:.medium)).opacity(selection == choice.value ? 1:0)
                            }.padding(10).frame(maxWidth:.infinity,alignment:.leading)
                                .background(selection == choice.value ? Color(white:0.93):Color(white:0.98),in:RoundedRectangle(cornerRadius:11))
                                .contentShape(RoundedRectangle(cornerRadius:11))
                        }.buttonStyle(.plain).accessibilityAddTraits(selection == choice.value ? .isSelected:[])
                    }
                }.padding(10).frame(width:220).background(Color(white:0.98)).preferredColorScheme(.light)
            }
    }
}

struct LightSettingsPanel:View {
    var onChooseWidth:(()->Void)? = nil
    var onAdvanced:(()->Void)? = nil
    @EnvironmentObject var model:AppModel
    private var hasRatio:Bool {model.settings.composition != .preserve}
    private var recommended:Bool {
        model.settings.width == 1080 && model.settings.quality == 99 && model.settings.composition == .preserve && model.settings.sharpenAmount == 0
    }
    var body:some View {
        VStack(alignment:.leading,spacing:8) {
            HStack {
                Text(L("Recommended settings")).font(.system(size:14,weight:.medium))
                Spacer(minLength:4)
                Button(recommended ? L("Applied"):L("Apply")) {
                    var settings=model.settings
                    settings.width=1080;settings.quality=99;settings.composition = .preserve;settings.sharpenAmount=0
                    model.commit(settings)
                }.buttonStyle(.plain).font(.system(size:11,weight:.medium)).foregroundStyle(.secondary).disabled(recommended)
            }
            Grid(alignment:.leading,horizontalSpacing:12,verticalSpacing:hasRatio ? 4:7) {
                GridRow {
                    label(L("Export folder"))
                    Button {model.chooseDestination()} label: {
                        HStack(spacing:7) {Image(systemName:"folder");Text(model.workspace.exportBesideSources ? L("Beside originals"):model.workspace.destination?.lastPathComponent ?? L("Choose folder…")).lineLimit(1).truncationMode(.middle);Spacer(minLength:0)}
                            .font(.system(size:12,weight:.regular)).padding(.horizontal,12).frame(height:30)
                            .background(Color(white:0.955),in:RoundedRectangle(cornerRadius:10))
                    }.buttonStyle(.plain).help(model.workspace.exportBesideSources ? L("A post. folder beside each original"):model.workspace.destination?.path ?? L("Choose export folder"))
                        .contextMenu {Button(L("Beside originals · post. folder"),action:model.useSourceFolders);Button(L("Choose another folder…"),action:model.chooseDestination)}
                }
                GridRow {
                    label(L("Photo width"))
                    if let onChooseWidth {
                        Button(action:onChooseWidth) {
                            HStack {Text(verbatim:"\(model.settings.width) px");Spacer();Image(systemName:"chevron.down").font(.system(size:10,weight:.medium))}
                                .font(.system(size:12,weight:.regular)).padding(.horizontal,12).frame(height:30)
                                .background(Color(white:0.955),in:RoundedRectangle(cornerRadius:10))
                        }.buttonStyle(.plain).accessibilityLabel(L("Photo width")).help(model.settings.width == 3072 ? L("3072 px · Experimental"):L("Choose photo width"))
                    } else {
                    PostSettingMenu(title:L("Photo width"),selection:model.binding(\.width),choices:[.init(value:1080,title:"1080 px",detail:L("Recommended starting point")),.init(value:1440,title:"1440 px"),.init(value:3072,title:"3072 px",detail:L("Experimental"))])
                    }
                }
                GridRow {
                    label(L("JPEG quality"))
                    HStack(spacing:8) {PostQualitySlider(value:model.binding(\.quality)).accessibilityLabel(L("JPEG quality"));Text("\(model.settings.quality)%").font(.system(size:12,weight:.regular)).monospacedDigit().frame(width:36,alignment:.trailing)}.frame(height:30)
                }
                GridRow {
                    label(L("Composition"))
                    PostSettingMenu(title:L("Composition"),selection:model.binding(\.composition),choices:[.init(value:.preserve,title:L("Preserve original")),.init(value:.crop,title:L("Crop")),.init(value:.pad,title:L("Add borders"))])
                }
                if hasRatio {
                    GridRow {label(L("Ratio"));PostSettingMenu(title:L("Ratio"),selection:model.binding(\.ratio),choices:PhotoRatio.allCases.map {.init(value:$0,title:$0.rawValue)})}
                }
                GridRow {
                    label(L("Sharpening"))
                    Toggle(L("Output sharpening"),isOn:Binding(get:{model.settings.sharpenAmount>0},set:{var s=model.settings;s.sharpenAmount=$0 ? 0.25:0;model.commit(s)})).labelsHidden().accessibilityLabel(L("Output sharpening")).frame(height:30)
                }
            }.toggleStyle(.switch).controlSize(.small)
            if !hasRatio {Text(L("1080 px · 99% · Preserve · Sharpening off")).font(.system(size:10)).foregroundStyle(.secondary)
                .help(L("Recommended local starting point. Instagram results have not been calibrated. Advanced settings are preserved when applying this set."))}
            if let onAdvanced {
                Button(action:onAdvanced) {
                    HStack {
                        Text(L("Advanced settings"))
                        Spacer()
                        Image(systemName:"arrow.up.right").font(.system(size:10,weight:.medium))
                    }.font(.system(size:12,weight:.regular)).foregroundStyle(Color(white:0.26))
                        .frame(height:26).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.padding(14).frame(maxWidth:.infinity,alignment:.leading)
            .background(.white,in:RoundedRectangle(cornerRadius:24))
    }
    private func label(_ text:String)->some View {Text(text).font(.system(size:14,weight:.medium)).foregroundStyle(Color(white:0.18)).frame(width:118,alignment:.leading)}
}
struct SettingsView:View {
    @State private var advanced=false
    var body:some View {
        PostSecondaryWindow(title:advanced ? L("Advanced settings"):L("Settings")) {
            if advanced {
                VStack(alignment:.leading,spacing:10) {
                    Button(L("Back to settings")) {advanced=false}.buttonStyle(.plain)
                    ScrollView {CompactAdvancedSettingsPanel()}
                }.padding(24)
            } else {
                VStack(alignment:.leading,spacing:14) {
                    LightSettingsPanel(onAdvanced:{advanced=true})
                    Spacer(minLength:0)
                }.padding(24)
            }
        }
    }
}
struct ResultsView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScrollView {
                VStack(alignment:.leading,spacing:14) {
                ForEach(model.workspace.queue) { row in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(row.source.lastPathComponent).bold()
                            Spacer()
                            if let result = row.result {
                                Button("Finder") { model.reveal(result.output) }
                                Button(L("Manifest…")) { model.saveManifest(row) }
                            } else if row.status == .failed || row.status == .cancelled {
                                Button(L("Retry")) { model.retry(row.id) }
                            }
                        }
                        Text(row.message).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
                }
            if !model.events.isEmpty {
                Text(L("Log")).font(.headline)
                ScrollView {
                    Text(model.events.joined(separator: "\n\n"))
                        .font(.caption).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.frame(maxHeight: 180)
            }
        }.padding(24)
    }
}

/// Shared approved lettering, with transparent paper and a readable accessibility name.
struct PostBrandWordmark:View {
    private static let artwork:NSImage? = Bundle.main.url(forResource:"PostWordmark",withExtension:"png").flatMap {NSImage(contentsOf:$0)}
    var body:some View {
        Group {
            if let image=Self.artwork {
                Image(nsImage:image).resizable().interpolation(.high).scaledToFit()
            } else {
                Text("post.").font(.system(size:30,weight:.semibold))
            }
        }.frame(width:88,height:42)
            .shadow(color:.black.opacity(0.12),radius:14,y:9)
            .accessibilityLabel("post.")
    }
}
