/**
 * 底部导航单项（图标 + 文案）
 */
@Component
export struct BottomNavItem {
  @Prop tabKey: string = '';
  @Prop title: string = '';
  @Prop symbol: Resource = $r('sys.symbol.more');
  @Prop selected: boolean = false;
  onSelect: (key: string) => void = (_k: string) => {};

  build() {
    Column({ space: 2 }) {
      SymbolGlyph(this.symbol)
        .fontSize(22)
        .fontColor([this.selected ? $r('app.color.accent') : $r('app.color.secondary_text')])
      Text(this.title)
        .fontSize(10)
        .fontColor(this.selected ? $r('app.color.accent') : $r('app.color.secondary_text'))
        .fontWeight(this.selected ? FontWeight.Medium : FontWeight.Normal)
        .maxLines(1)
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.onSelect(this.tabKey);
    })
  }
}
