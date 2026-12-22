//
//  InlineLogo.swift
//  TechMap
//
//  Created by Joel Grayson on 6/28/25.
//

import SwiftUI
import Kingfisher

struct InlineLogo: View {
    let imageName: String
    
    var body: some View {
        KFImage(imageURL(imageName: imageName)) //cached, unlike AsyncImage
            .placeholder { ProgressView() }
            .resizable()
            .frame(width: Styles.charIconSize, height: Styles.charIconSize)
    }
}

#Preview {
    InlineLogo(imageName: "apple.com.jpg")
}

