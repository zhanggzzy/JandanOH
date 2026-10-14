@Component
export struct EmptyView {
  @Prop message: string = '暂无内容';
  @Prop actionText: string = '重试';
  onRetry?: () => void;

  build() {
    Column({ space: 16 }) {
      Text(this.message)
        .fontSize(15)
        .fontColor($r('app.color.secondary_text'))
        .textAlign(TextAlign.Center)
        .padding({ left: 24, right: 24 })
      if (this.onRetry) {
        Button(this.actionText)
          .backgroundColor($r('app.color.accent'))
          .fontColor(Color.White)
          .height(40)
          .padding({ left: 24, right: 24 })
          .onClick(() => {
            this.onRetry?.();
          })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }
}
