@Component
export struct LoadingView {
  @Prop tip: string = '加载中…';

  build() {
    Column() {
      LoadingProgress()
        .width(48)
        .height(48)
        .color($r('app.color.accent'))
      Text(this.tip)
        .fontSize(14)
        .fontColor($r('app.color.secondary_text'))
        .margin({ top: 12 })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}
