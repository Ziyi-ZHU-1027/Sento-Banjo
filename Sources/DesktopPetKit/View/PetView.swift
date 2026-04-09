import SwiftUI

public struct PetView: View {
    @ObservedObject public var animator: PetAnimator

    public init(animator: PetAnimator) {
        self.animator = animator
    }

    public var body: some View {
        ZStack {
            Image(nsImage: animator.currentImage)
                .interpolation(.none)
                .resizable()
                .frame(width: 320, height: 320)
                .offset(y: animator.jumpOffset)
                .onTapGesture {
                    animator.triggerInteraction()
                }

            ForEach(animator.hearts) { heart in
                Text("♥")
                    .font(.system(size: heart.size))
                    .foregroundColor(.pink)
                    .opacity(heart.alpha)
                    .position(x: heart.x, y: heart.y)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: 320, height: 320)
    }
}
