//
//  HomeView.swift
//  boilerplate-ios-swiftui
//
//  Created by Cagri Gider on 14.08.2022.
//  Copyright © 2022 Adesso Turkey. All rights reserved.
//

import SwiftUI
 #if PULSE
 import PulseUI
 #endif

struct HomeView: View {
    @State private var showPulse = false
    var body: some View {
        if #available(iOS 16.0, *) {
            TimelapseView()
        } else {
            ZStack {
                Color.red
                VStack {
                    Text("Требуется iOS 16.0 или выше")
                        .font(.largeTitle)
                        .bold()
                        .foregroundColor(.white)
                }
            }
            .ignoresSafeArea()
        }
    }

    @ViewBuilder
    func pulseView() -> some View {
    #if PULSE
        ConsoleView()
            .navigationBarItems(leading: Button("Close") { showPulse = false })
    #else
        EmptyView()
    #endif
    }

}

struct HomeView_Previews: PreviewProvider {
    static var previews: some View {
        HomeView()
    }
}
