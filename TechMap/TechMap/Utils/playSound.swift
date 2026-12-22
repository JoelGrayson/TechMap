//
//  playSound.swift
//  TechMap
//
//  Created by Joel Grayson on 6/28/25.
//

import Foundation
import AVFoundation

var audioPlayer: AVAudioPlayer?

func playSound(named fileName: String) {
    guard let soundURL = Bundle.main.url(forResource: fileName, withExtension: "m4a") else { return }
    
    do {
        audioPlayer = try AVAudioPlayer(contentsOf: soundURL)
        audioPlayer?.prepareToPlay()
        try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default) //does not stop the music the user is playing
        try AVAudioSession.sharedInstance().setActive(true)
        audioPlayer?.play()
    } catch {
        print("Error playing sound: \(error)")
    }
}

