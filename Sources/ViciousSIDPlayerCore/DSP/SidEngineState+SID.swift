import Foundation

extension SidEngineState {
    private func combinedWF(channel: Int, wfarray: [Double], index: Int, differ6581: Bool) -> Double {
        var idx = index
        if differ6581 && SID_model == 6581.0 { idx &= 0x7FF }
        let safeIdx = max(0, min(wfarray.count - 1, idx))
        // Mittelwert aus aktuellem und vorigem Tabellenwert — das glaettet den
        // Sprung zwischen zwei Abtastpunkten der kombinierten Wellenform. Der
        // Wert ist reine Zwischenrechnung und war frueher unnoetig ein Feld der
        // Klasse; als lokale Groesse teilt ihn kein anderer Kanal mehr.
        let smoothed = (wfarray[safeIdx] + prevwavdata[channel]) / 2.0
        prevwavdata[channel] = wfarray[safeIdx]
        return smoothed
    }

    func renderSID(num: Int, SIDaddr: Int) -> Double {
        SID_model = preferred_SID_model[num]
        var filtin = 0.0
        var output = 0.0
        var audibleFilterInput = 0.0
        var mutedFilterOutput = 0.0
        var allMuted = true

        // Alle Stimmen verwenden dieselben Filterparameter des Chips.
        var cutoff = Double(memory[SIDaddr + 0x15] & 7) / 8.0 + Double(memory[SIDaddr + 0x16]) + 0.2
        var resonance = 1.0
        if SID_model == 8580.0 {
            cutoff = 1.0 - exp(cutoff * cutoff_ratio_8580)
            // 4 - (nibble) muss signed gerechnet werden (Ergebnis kann negativ
            // sein). In UInt8 wuerde 4 - 15 underflowen und trappen; in C wird
            // der uint8-Ausdruck zu int promotet. Daher explizit ueber Int.
            resonance = pow(2.0, Double(4 - Int(memory[SIDaddr + 0x17] >> 4)) / 8.0)
        } else {
            let register = Int(memory[SIDaddr + 0x16]) << 3 | Int(memory[SIDaddr + 0x15] & 7)
            cutoff = cutoffCoefficients6581[register]
            let resNibble = memory[SIDaddr + 0x17]
            resonance = (resNibble > 0x5F) ? 8.0 / Double(resNibble >> 4) : 1.41
        }

        let startChannel = num * SID_CHANNEL_AMOUNT
        for channel in startChannel..<(startChannel + SID_CHANNEL_AMOUNT) {
            let prevgate = ADSRstate[channel] & GATE_BITMASK
            let chnadd = SIDaddr + (channel - startChannel) * 7
            let ctrl = memory[chnadd + 4]
            let wf = ctrl & 0xF0
            let test = ctrl & TEST_BITMASK
            let SR = memory[chnadd + 6]
            var tmp = 0

            // ADSR Envelope
            if prevgate != (ctrl & GATE_BITMASK) {
                if prevgate != 0 {
                    ADSRstate[channel] &= UInt8(0xFF - (GATE_BITMASK | ATTACK_BITMASK | DECAYSUSTAIN_BITMASK))
                } else {
                    ADSRstate[channel] = GATE_BITMASK | ATTACK_BITMASK | DECAYSUSTAIN_BITMASK
                    if (SR & 0xF) > (prevSR[channel] & 0xF) { tmp = 1 }
                }
            }
            prevSR[channel] = SR

            ratecnt[channel] += clk_ratio
            if ratecnt[channel] >= 0x8000 { ratecnt[channel] -= 0x8000 }

            var step = 0
            var period = 0.0
            if (ADSRstate[channel] & ATTACK_BITMASK) != 0 {
                step = Int(memory[chnadd + 5] >> 4)
                period = ADSRperiods[step]
            } else if (ADSRstate[channel] & DECAYSUSTAIN_BITMASK) != 0 {
                step = Int(memory[chnadd + 5] & 0xF)
                period = ADSRperiods[step]
            } else {
                step = Int(SR & 0xF)
                period = ADSRperiods[step]
            }

            let stepRate = ADSRstep[step]

            if ratecnt[channel] >= period && ratecnt[channel] < period + clk_ratio && tmp == 0 {
                ratecnt[channel] -= period
                var expThreshold = 0.0
                let envVal = Int(envcnt[channel])
                if envVal >= 0 && envVal < ADSR_exptable.count {
                    expThreshold = ADSR_exptable[envVal]
                }

                expcnt[channel] += 1.0
                if (ADSRstate[channel] & ATTACK_BITMASK) != 0 || expcnt[channel] >= expThreshold {
                    if (ADSRstate[channel] & HOLDZERO_BITMASK) == 0 {
                        if (ADSRstate[channel] & ATTACK_BITMASK) != 0 {
                            envcnt[channel] += stepRate
                            if envcnt[channel] >= 0xFF {
                                envcnt[channel] = 0xFF
                                ADSRstate[channel] &= ~ATTACK_BITMASK
                            }
                        } else if (ADSRstate[channel] & DECAYSUSTAIN_BITMASK) == 0
                            || envcnt[channel] > Double((SR >> 4) + (SR & 0xF0))
                        {
                            envcnt[channel] -= stepRate
                            if envcnt[channel] <= 0.0 && envcnt[channel] + stepRate != 0.0 {
                                envcnt[channel] = 0.0
                                ADSRstate[channel] |= HOLDZERO_BITMASK
                            }
                        }
                    }
                    expcnt[channel] = 0.0
                }
            }
            envcnt[channel] = Double(Int(envcnt[channel]) & 0xFF)

            // Waveform Generator
            let accuadd = Double(UInt32(memory[chnadd]) | UInt32(memory[chnadd + 1]) << 8) * clk_ratio
            if test != 0 || ((ctrl & SYNC_BITMASK) != 0 && sourceMSBrise[num] != 0) {
                phaseaccu[channel] = 0.0
            } else {
                phaseaccu[channel] += accuadd
                if phaseaccu[channel] > 0xFFFFFF { phaseaccu[channel] -= 0x1000000 }
            }
            let MSB = Double(Int(phaseaccu[channel]) & 0x800000)
            if MSB > (prevaccu[channel] - Double(Int(prevaccu[channel]) & ~0x800000)) {
                sourceMSBrise[num] = 1
            } else {
                sourceMSBrise[num] = 0
            }

            var wfout = 0.0
            if (wf & NOISE_BITMASK) != 0 {
                var lfsr = noise_LFSR[channel]
                let phaseDiff = (Int(phaseaccu[channel]) & 0x100000) != (Int(prevaccu[channel]) & 0x100000)
                if phaseDiff || accuadd >= 0x100000 {
                    let feedback = ((lfsr & 0x400000) >> 22) ^ ((lfsr & 0x20000) >> 17)
                    lfsr = ((lfsr << 1) | feedback | (test != 0 ? 1 : 0)) & 0x7FFFFF
                    noise_LFSR[channel] = lfsr
                }

                // Map the LFSR bits to the 12-bit noise output
                let bit0 = Double((lfsr & 0x100000) >> 5)
                let bit1 = Double((lfsr & 0x40000) >> 4)
                let bit2 = Double((lfsr & 0x4000) >> 1)
                let bit3 = Double((lfsr & 0x800) << 1)
                let bit4 = Double((lfsr & 0x200) << 2)
                let bit5 = Double((lfsr & 0x20) << 5)
                let bit6 = Double((lfsr & 0x04) << 7)
                let bit7 = Double((lfsr & 0x01) << 8)

                wfout = (wf & 0x70) != 0 ? 0.0 : (bit0 + bit1 + bit2 + bit3 + bit4 + bit5 + bit6 + bit7)
            } else if (wf & PULSE_BITMASK) != 0 {
                let pw = Double(UInt16(memory[chnadd + 2]) | UInt16(memory[chnadd + 3] & 0xF) << 8) * 16.0
                // Wirksame Pulsbreite: sehr schmale und sehr breite Pulse kann der
                // SID bei hohen Frequenzen nicht mehr aufloesen, deshalb begrenzt
                // jsSID sie nach unten UND oben. Beide Schranken leiten sich aus
                // derselben Groesse ab — accuadd um 9 Bit nach rechts geschoben:
                // sie selbst ist die Untergrenze, ihre 16-Bit-Spiegelung
                // (XOR 0xFFFF) die Obergrenze.
                //
                // Frueher stand hier fuer die Obergrenze `Int(accuadd) ^ 0xFFFF`,
                // also die Spiegelung des UNGESCHOBENEN Werts. Das ergab je nach
                // Frequenz eine viel zu strenge oder gar keine Begrenzung; die
                // native Engine klang bei Puls-Stimmen hoerbar anders als die
                // HTML5-Engine des Projekts und als jsSID 0.9.1 (Nachweis:
                // Tests/parity-html5.sh).
                let accuShifted = Int(accuadd) >> 9
                let pwLowerBound = Double(accuShifted)
                let pwUpperBound = Double(accuShifted ^ 0xFFFF)
                var activePw = pw
                if pw > 0.0 && pw < pwLowerBound { activePw = pwLowerBound }
                if activePw > pwUpperBound { activePw = pwUpperBound }

                let phaseVal = Double(Int(phaseaccu[channel]) >> 8)
                if wf == PULSE_BITMASK {
                    // `step` steuert, wie steil die Puls-Flanke im Sample-Raster
                    // nachgebildet wird. Je langsamer der Oszillator laeuft (kleines
                    // accuadd), desto groesser step und desto haerter die Flanke.
                    // Unterhalb von 0x10000 kommt der Oszillator pro Sample nicht
                    // einmal einen vollen 16-Bit-Schritt voran — dann ist gar keine
                    // Glaettung mehr noetig und step wird unendlich, also die ideale
                    // Rechteckflanke. Die HTML5-Engine des Projekts erreicht das ueber
                    // die IEEE-Division durch null; hier stand frueher ersatzweise 256,
                    // also ausgerechnet die weichste statt der haertesten Flanke.
                    let step = 256.0 / Double(Int(accuadd) >> 16)
                    if test != 0 {
                        wfout = 65535.0
                    } else if phaseVal < activePw {
                        var lim = (65535.0 - activePw) * step
                        if lim > 65535.0 { lim = 65535.0 }
                        wfout = lim - (activePw - phaseVal) * step
                        if wfout < 0.0 { wfout = 0.0 }
                    } else {
                        var lim = activePw * step
                        if lim > 65535.0 { lim = 65535.0 }
                        wfout = (65535.0 - phaseVal) * step - lim
                        if wfout >= 0.0 { wfout = 65535.0 }
                        // JavaScript schneidet hier mit ToInt32 auf 32 Bit zu; fuer
                        // Unendlich und NaN liefert das eine 0. Swift wuerde bei beidem
                        // hart abstuerzen, deshalb dieselbe Regel ausdruecklich
                        // nachbilden — gleiches Muster wie beim OSC3-Readback weiter
                        // unten. Nicht-endlich wird hier tatsaechlich erreicht, seit
                        // step bei langsamen Oszillatoren unendlich sein darf.
                        wfout = wfout.isFinite ? Double(Int(wfout) & 0xFFFF) : 0.0
                    }
                } else {
                    wfout = (phaseVal >= activePw || test != 0) ? 65535.0 : 0.0
                    if (wf & TRI_BITMASK) != 0 {
                        if (wf & SAW_BITMASK) != 0 {
                            wfout =
                                wfout != 0.0
                                ? combinedWF(
                                    channel: channel, wfarray: waveTables.pulseTriSaw, index: Int(phaseVal) >> 4,
                                    differ6581: true) : 0.0
                        } else {
                            let ringVal = (ctrl & RING_BITMASK) != 0 ? Int(sourceMSB[num]) : 0
                            let tmpPhase = Int(phaseaccu[channel]) ^ ringVal
                            let combinedIdx = (tmpPhase ^ ((tmpPhase & 0x800000) != 0 ? 0xFFFFFF : 0)) >> 11
                            wfout =
                                wfout != 0.0
                                ? combinedWF(
                                    channel: channel, wfarray: waveTables.pulseSaw, index: combinedIdx,
                                    differ6581: false) : 0.0
                        }
                    } else if (wf & SAW_BITMASK) != 0 {
                        wfout =
                            wfout != 0.0
                            ? combinedWF(
                                channel: channel, wfarray: waveTables.pulseSaw, index: Int(phaseVal) >> 4,
                                differ6581: true) : 0.0
                    }
                }
            } else if (wf & SAW_BITMASK) != 0 {
                wfout = Double(Int(phaseaccu[channel]) >> 8)
                if (wf & TRI_BITMASK) != 0 {
                    wfout = combinedWF(
                        channel: channel, wfarray: waveTables.triSaw, index: Int(wfout) >> 4, differ6581: true)
                } else {
                    let step = accuadd / 18874368.0  // 0x1200000
                    wfout += wfout * step
                    if wfout > 65535.0 {
                        wfout = 65535.0 - (wfout - 65536.0) / step
                    }
                }
            } else if (wf & TRI_BITMASK) != 0 {
                let ringVal = Double((ctrl & RING_BITMASK) != 0 ? Int(sourceMSB[num]) : 0)
                let combinedPhase = Double(Int(phaseaccu[channel]) ^ Int(ringVal))
                let checkVal = Int(combinedPhase) & 0x800000
                let absVal = (checkVal != 0) ? Double(0xFFFFFF - Int(combinedPhase)) : combinedPhase
                wfout = absVal / 128.0  // scale to 12-bit representation (equivalent to >> 7)
            }

            if wf != 0 { prevwfout[channel] = wfout } else { wfout = prevwfout[channel] }
            prevaccu[channel] = phaseaccu[channel]
            sourceMSB[num] = MSB

            let signal = (wfout - 32768.0) * (envcnt[channel] / 256.0)
            let routed = (memory[SIDaddr + 0x17] & FILTSW[channel]) != 0
            let input = routed ? signal : 0.0
            filtin += input

            // Das gemeinsame Filtermodell ist linear. Eigene warme Beiträge
            // erlauben Mute erst am Ausgang, auch nach einem Routingwechsel.
            // Der volle Chipfilter behält dadurch seine bisherige Rechnung.
            let voiceHighpass = input + voiceBandpass[channel] * resonance + voiceLowpass[channel]
            let voiceNextBandpass = voiceBandpass[channel] - voiceHighpass * cutoff
            let voiceNextLowpass = voiceLowpass[channel] + voiceNextBandpass * cutoff
            voiceBandpass[channel] = voiceNextBandpass
            voiceLowpass[channel] = voiceNextLowpass
            if voiceMuted[channel] {
                if (memory[SIDaddr + 0x18] & HIGHPASS_BITMASK) != 0 { mutedFilterOutput -= voiceHighpass }
                if (memory[SIDaddr + 0x18] & BANDPASS_BITMASK) != 0 { mutedFilterOutput -= voiceNextBandpass }
                if (memory[SIDaddr + 0x18] & LOWPASS_BITMASK) != 0 { mutedFilterOutput += voiceNextLowpass }
            } else {
                allMuted = false
                if routed {
                    audibleFilterInput += signal
                } else if (channel % SID_CHANNEL_AMOUNT) != 2 || (memory[SIDaddr + 0x18] & OFF3_BITMASK) == 0 {
                    output += signal
                }
            }
        }

        // Update ENV3/OSC3 read-backs
        if (memory[1] & 3) != 0 {
            // OSC3-Readback ($D41B) = oberes Byte des Oszillators. Im C-Original
            // truncatet die Zuweisung an uint8 implizit; die combined-waveform-
            // Mathematik kann prevwfout aber aus dem 16-Bit-Bereich treiben, sodass
            // das gepruefte UInt8(...) crasht. Daher byte-truncating (und nicht-
            // finite/absurde Ausreisser auf 0), statt zu trappen.
            let osc3 = prevwfout[startChannel + 2]
            let osc3Int = osc3.isFinite ? Int(max(-16_777_216.0, min(16_777_216.0, osc3))) : 0
            memory[SIDaddr + 0x1B] = UInt8(truncatingIfNeeded: osc3Int >> 8)
        }
        memory[SIDaddr + 0x1C] = UInt8(envcnt[startChannel + 2])

        let bandpassVal = filtin + prevbandpass[num] * resonance + prevlowpass[num]
        var outputFiltered = output

        // Filter-Zustand IMMER weiterrechnen (warm halten fuers Wiedereinschalten),
        // die Filter-Anteile aber nur bei aktivem Filter in den Mix geben. Bei
        // Bypass gehen die eigentlich gefilterten Stimmen stattdessen roh dazu.
        if filterEnabled && (memory[SIDaddr + 0x18] & HIGHPASS_BITMASK) != 0 { outputFiltered -= bandpassVal }

        let nextBandpass = prevbandpass[num] - bandpassVal * cutoff
        prevbandpass[num] = nextBandpass
        if filterEnabled && (memory[SIDaddr + 0x18] & BANDPASS_BITMASK) != 0 { outputFiltered -= nextBandpass }

        let nextLowpass = prevlowpass[num] + nextBandpass * cutoff
        prevlowpass[num] = nextLowpass
        if filterEnabled && (memory[SIDaddr + 0x18] & LOWPASS_BITMASK) != 0 { outputFiltered += nextLowpass }

        if filterEnabled { outputFiltered -= mutedFilterOutput } else { outputFiltered += audibleFilterInput }
        // Bei komplett stummem Chip auch Rundungsreste der Subtraktion entfernen.
        if allMuted { outputFiltered = 0 }

        let scaledVol = Double(memory[SIDaddr + 0x18] & 0xF)
        return (outputFiltered / OUTPUT_SCALEDOWN) * scaledVol
    }

    // Synthetisiert EIN Sample: CPU-Emulation vorantreiben und jeden aktiven
    // SID-Chip einzeln rendern (chipOut). play()/playStereo() mischen daraus.
}
