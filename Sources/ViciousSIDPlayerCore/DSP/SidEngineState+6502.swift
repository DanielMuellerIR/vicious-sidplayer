extension SidEngineState {
    func stepCPU() -> Int {
        IR = memory[Int(PC)]
        cycles = 2
        storadd = 0

        if (IR & 1) != 0 {
            switch IR & 0x1F {
            case 1, 3:
                let base = Int(memory[Int(PC &+ 1) & 0xFFFF] &+ X)
                addr = UInt32(memory[base & 0xFFFF]) | UInt32(memory[(base &+ 1) & 0xFF]) << 8
                PC = PC &+ 1
                cycles = 6
            case 0x11, 0x13:
                let base = Int(memory[Int(PC &+ 1) & 0xFFFF])
                addr = (UInt32(memory[base & 0xFFFF]) | UInt32(memory[(base &+ 1) & 0xFF]) << 8) &+ UInt32(Y)
                PC = PC &+ 1
                cycles = 6
            case 0x19, 0x1F:
                addr = (UInt32(memory[Int(PC &+ 1) & 0xFFFF]) | UInt32(memory[Int(PC &+ 2) & 0xFFFF]) << 8) &+ UInt32(Y)
                PC = PC &+ 2
                cycles = 5
            case 0x1D:
                addr = (UInt32(memory[Int(PC &+ 1) & 0xFFFF]) | UInt32(memory[Int(PC &+ 2) & 0xFFFF]) << 8) &+ UInt32(X)
                PC = PC &+ 2
                cycles = 5
            case 0xD, 0xF:
                addr = UInt32(memory[Int(PC &+ 1) & 0xFFFF]) | UInt32(memory[Int(PC &+ 2) & 0xFFFF]) << 8
                PC = PC &+ 2
                cycles = 4
            case 0x15:
                addr = UInt32(memory[Int(PC &+ 1) & 0xFFFF] &+ X)
                PC = PC &+ 1
                cycles = 4
            case 5, 7:
                addr = UInt32(memory[Int(PC &+ 1) & 0xFFFF])
                PC = PC &+ 1
                cycles = 3
            case 0x17:
                addr = UInt32(memory[Int(PC &+ 1) & 0xFFFF] &+ Y)
                PC = PC &+ 1
                cycles = 4
            case 9, 0xB:
                PC = PC &+ 1
                addr = UInt32(PC)
                cycles = 2
            default: break
            }

            addr &= 0xFFFF
            let mVal = Int(memory[Int(addr)])
            switch IR & 0xE0 {
            case 0x60:  // ADC
                let carry = Int(ST & 1)
                let tA = Int(A)
                let sum = tA + mVal + carry
                ST &= 20
                ST |= UInt8(((sum & 0xFF) & 128) | (sum > 255 ? 1 : 0))
                A = UInt8(sum & 0xFF)
                let zeroFlag: UInt8 = (A == 0) ? 2 : 0
                let overflowFlag: UInt8 = (((~(tA ^ mVal) & (tA ^ sum)) & 0x80) != 0) ? 64 : 0
                ST |= zeroFlag | overflowFlag
            case 0xE0:  // SBC
                let carry = (ST & 1) == 0 ? 1 : 0
                let tA = Int(A)
                let diff = tA - mVal - carry
                ST &= 20
                ST |= UInt8(((diff & 0xFF) & 128) | (diff >= 0 ? 1 : 0))
                A = UInt8(diff & 0xFF)
                let zeroFlag: UInt8 = (A == 0) ? 2 : 0
                let overflowFlag: UInt8 = ((((tA ^ mVal) & (tA ^ diff)) & 0x80) != 0) ? 64 : 0
                ST |= zeroFlag | overflowFlag
            case 0xC0:  // CMP
                let diff = Int(A) - mVal
                ST &= 124
                ST |= UInt8(((diff & 0xFF) == 0 ? 2 : 0) | ((diff & 0xFF) & 128) | (diff >= 0 ? 1 : 0))
            case 0x00:  // ORA
                A |= UInt8(mVal)
                ST &= 125
                ST |= UInt8((A == 0 ? 2 : 0) | (A & 128))
            case 0x20:  // AND
                A &= UInt8(mVal)
                ST &= 125
                ST |= UInt8((A == 0 ? 2 : 0) | (A & 128))
            case 0x40:  // EOR
                A ^= UInt8(mVal)
                ST &= 125
                ST |= UInt8((A == 0 ? 2 : 0) | (A & 128))
            case 0xA0:  // LDA
                A = UInt8(mVal)
                ST &= 125
                ST |= UInt8((A == 0 ? 2 : 0) | (A & 128))
                if (IR & 3) == 3 { X = A }
            case 0x80:  // STA
                let storeVal = A & (((IR & 3) == 3) ? X : 0xFF)
                memory[Int(addr)] = storeVal
                storadd = addr
            default: break
            }
        } else if (IR & 2) != 0 {
            switch IR & 0x1F {
            case 0x1E:
                let reg = ((IR & 0xC0) != 0x80) ? X : Y
                addr = UInt32(memory[Int(PC &+ 1) & 0xFFFF]) | UInt32(memory[Int(PC &+ 2) & 0xFFFF]) << 8
                addr = addr &+ UInt32(reg)
                PC = PC &+ 2
                cycles = 5
            case 0xE:
                addr = UInt32(memory[Int(PC &+ 1) & 0xFFFF]) | UInt32(memory[Int(PC &+ 2) & 0xFFFF]) << 8
                PC = PC &+ 2
                cycles = 4
            case 0x16:
                let reg = ((IR & 0xC0) != 0x80) ? X : Y
                addr = UInt32(memory[Int(PC &+ 1) & 0xFFFF] &+ reg)
                PC = PC &+ 1
                cycles = 4
            case 6:
                addr = UInt32(memory[Int(PC &+ 1) & 0xFFFF])
                PC = PC &+ 1
                cycles = 3
            case 2:
                PC = PC &+ 1
                addr = UInt32(PC)
                cycles = 2
            default: break
            }

            addr &= 0xFFFF
            switch IR & 0xE0 {
            case 0x00:  // ASL
                ST &= 0xFE
                if (IR & 0xF) == 0xA {
                    ST |= (A & 128) >> 7
                    A = A << 1
                    ST &= 125
                    ST |= UInt8((A == 0 ? 2 : 0) | (A & 128))
                } else {
                    let mVal = memory[Int(addr)]
                    ST |= (mVal & 128) >> 7
                    let res = mVal << 1
                    memory[Int(addr)] = res
                    ST &= 125
                    ST |= UInt8((res == 0 ? 2 : 0) | (res & 128))
                    cycles += 2
                }
            case 0x20:  // ROL
                let carry: UInt8 = (ST & 1)
                if (IR & 0xF) == 0xA {
                    let oldA = A
                    A = (A << 1) | carry
                    ST &= 60
                    ST |= ((oldA & 128) >> 7) | (A & 128) | (A == 0 ? 2 : 0)
                } else {
                    let mVal = memory[Int(addr)]
                    let res = (mVal << 1) | carry
                    memory[Int(addr)] = res
                    ST &= 60
                    ST |= ((mVal & 128) >> 7) | (res & 128) | (res == 0 ? 2 : 0)
                    cycles += 2
                }
            case 0x40:  // LSR
                ST &= 0xFE
                if (IR & 0xF) == 0xA {
                    ST |= (A & 1)
                    A = A >> 1
                    ST &= 125
                    ST |= UInt8((A == 0 ? 2 : 0) | (A & 128))
                } else {
                    let mVal = memory[Int(addr)]
                    ST |= (mVal & 1)
                    let res = mVal >> 1
                    memory[Int(addr)] = res
                    ST &= 125
                    ST |= UInt8((res == 0 ? 2 : 0) | (res & 128))
                    cycles += 2
                }
            case 0x60:  // ROR
                let carry: UInt8 = (ST & 1) << 7
                if (IR & 0xF) == 0xA {
                    let oldA = A
                    A = (A >> 1) | carry
                    ST &= 60
                    ST |= (oldA & 1) | (A & 128) | (A == 0 ? 2 : 0)
                } else {
                    let mVal = memory[Int(addr)]
                    let res = (mVal >> 1) | carry
                    memory[Int(addr)] = res
                    ST &= 60
                    ST |= (mVal & 1) | (res & 128) | (res == 0 ? 2 : 0)
                    cycles += 2
                }
            case 0xC0:  // DEC / DEX
                if (IR & 4) != 0 {
                    var res = memory[Int(addr)]
                    res = res &- 1
                    memory[Int(addr)] = res
                    ST &= 125
                    ST |= UInt8((res == 0 ? 2 : 0) | (res & 128))
                    cycles += 2
                } else {
                    X = X &- 1
                    ST &= 125
                    ST |= UInt8((X == 0 ? 2 : 0) | (X & 128))
                }
            case 0xA0:  // LDX / TAX / TSX
                if (IR & 0xF) != 0xA {
                    X = memory[Int(addr)]
                } else if (IR & 0x10) != 0 {
                    X = SP
                    ST &= 125
                    ST |= UInt8((X == 0 ? 2 : 0) | (X & 128))
                    PC = PC &+ 1
                    PC &= 0xFFFF
                    return 0
                } else {
                    X = A
                }
                ST &= 125
                ST |= UInt8((X == 0 ? 2 : 0) | (X & 128))
            case 0x80:  // STX / TXS / TXA
                if (IR & 4) != 0 {
                    memory[Int(addr)] = X
                    storadd = addr
                } else if (IR & 0x10) != 0 {
                    SP = X
                } else {
                    A = X
                    ST &= 125
                    ST |= UInt8((A == 0 ? 2 : 0) | (A & 128))
                }
            case 0xE0:  // INC / NOP
                if (IR & 4) != 0 {
                    var res = memory[Int(addr)]
                    res = res &+ 1
                    memory[Int(addr)] = res
                    ST &= 125
                    ST |= UInt8((res == 0 ? 2 : 0) | (res & 128))
                    cycles += 2
                }
            default: break
            }
        } else if (IR & 0xC) == 8 {
            // Implied branch instructions, stack, flags
            switch IR & 0xF0 {
            case 0x60:  // PLA
                SP = SP &+ 1
                A = memory[0x100 + Int(SP)]
                ST &= 125
                ST |= UInt8((A == 0 ? 2 : 0) | (A & 128))
                cycles = 4
            case 0xC0:  // INY
                Y = Y &+ 1
                ST &= 125
                ST |= UInt8((Y == 0 ? 2 : 0) | (Y & 128))
            case 0xE0:  // INX
                X = X &+ 1
                ST &= 125
                ST |= UInt8((X == 0 ? 2 : 0) | (X & 128))
            case 0x80:  // DEY
                Y = Y &- 1
                ST &= 125
                ST |= UInt8((Y == 0 ? 2 : 0) | (Y & 128))
            case 0x00:  // PHP
                memory[0x100 + Int(SP)] = ST
                SP = SP &- 1
                cycles = 3
            case 0x20:  // PLP
                SP = SP &+ 1
                ST = memory[0x100 + Int(SP)]
                cycles = 4
            case 0x40:  // PHA
                memory[0x100 + Int(SP)] = A
                SP = SP &- 1
                cycles = 3
            case 0x90:  // TYA
                A = Y
                ST &= 125
                ST |= UInt8((A == 0 ? 2 : 0) | (A & 128))
            case 0xA0:  // TAY
                Y = A
                ST &= 125
                ST |= UInt8((Y == 0 ? 2 : 0) | (Y & 128))
            default:  // Flag set/clears
                let flagIndex = Int(IR >> 5)
                let flagVal = flagsw[flagIndex]
                if (flagVal & 0x20) != 0 {
                    ST |= (flagVal & 0xDF)
                } else {
                    ST &= ~(flagVal & 0xDF)
                }
            }
        } else {
            if (IR & 0x1F) == 0x10 {  // Relative Branch
                PC = PC &+ 1
                var tOffset = Int(memory[Int(PC)])
                if (tOffset & 0x80) != 0 {
                    tOffset -= 0x100
                }
                let flagCheck = branchflag[Int(IR >> 6)]
                let condition = (ST & flagCheck) != 0
                let shouldBranch = (IR & 0x20) != 0 ? condition : !condition
                if shouldBranch {
                    PC = UInt16((Int(PC) + tOffset) & 0xFFFF)
                    cycles = 3
                }
            } else {
                switch IR & 0x1F {
                case 0:
                    PC = PC &+ 1
                    addr = UInt32(PC)
                    cycles = 2
                case 0x1C:
                    addr =
                        (UInt32(memory[Int(PC &+ 1) & 0xFFFF]) | UInt32(memory[Int(PC &+ 2) & 0xFFFF]) << 8)
                        &+ UInt32(X)
                    PC = PC &+ 2
                    cycles = 5
                case 0xC:
                    addr = UInt32(memory[Int(PC &+ 1) & 0xFFFF]) | UInt32(memory[Int(PC &+ 2) & 0xFFFF]) << 8
                    PC = PC &+ 2
                    cycles = 4
                case 0x14:
                    addr = UInt32(memory[Int(PC &+ 1) & 0xFFFF] &+ X)
                    PC = PC &+ 1
                    cycles = 4
                case 4:
                    addr = UInt32(memory[Int(PC &+ 1) & 0xFFFF])
                    PC = PC &+ 1
                    cycles = 3
                default: break
                }

                addr &= 0xFFFF
                switch IR & 0xE0 {
                case 0x00:  // BRK
                    memory[0x100 + Int(SP)] = UInt8(PC / 256)
                    SP = SP &- 1
                    memory[0x100 + Int(SP)] = UInt8(PC % 256)
                    SP = SP &- 1
                    memory[0x100 + Int(SP)] = ST
                    SP = SP &- 1
                    PC = (UInt16(memory[0xFFFE]) | UInt16(memory[0xFFFF]) << 8) &- 1
                    cycles = 7
                case 0x20:  // JSR / BIT
                    if (IR & 0xF) != 0 {
                        ST &= 0x3D
                        let mVal = memory[Int(addr)]
                        let zeroFlag: UInt8 = ((A & mVal) == 0 ? 2 : 0)
                        ST |= (mVal & 0xC0) | zeroFlag
                    } else {
                        let retPC = PC &+ 1
                        memory[0x100 + Int(SP)] = UInt8(retPC / 256)
                        SP = SP &- 1
                        memory[0x100 + Int(SP)] = UInt8(retPC % 256)
                        SP = SP &- 1
                        PC = (UInt16(memory[Int(addr)]) | UInt16(memory[Int(addr + 1) & 0xFFFF]) << 8) &- 1
                        cycles = 6
                    }
                case 0x40:  // RTI / JMP
                    if (IR & 0xF) != 0 {
                        PC = UInt16(addr) &- 1
                        cycles = 3
                    } else {
                        if SP >= 0xFF { return 0xFE }
                        SP = SP &+ 1
                        ST = memory[0x100 + Int(SP)]
                        SP = SP &+ 1
                        let low = UInt16(memory[0x100 + Int(SP)])
                        SP = SP &+ 1
                        let high = UInt16(memory[0x100 + Int(SP)])
                        PC = (low | high << 8) &- 1
                        cycles = 6
                    }
                case 0x60:  // RTS / JMP indirect
                    if (IR & 0xF) != 0 {
                        let low = UInt16(memory[Int(addr)])
                        // Beim indirekten JMP bleibt das obere Adressbyte an der Seitengrenze erhalten.
                        let high = UInt16(memory[Int((addr & 0xFF00) | UInt32((addr + 1) & 0xFF))])
                        PC = (low | high << 8) &- 1
                        cycles = 5
                    } else {
                        if SP >= 0xFF { return 0xFF }
                        SP = SP &+ 1
                        let low = UInt16(memory[0x100 + Int(SP)])
                        SP = SP &+ 1
                        let high = UInt16(memory[0x100 + Int(SP)])
                        PC = (low | high << 8)
                        cycles = 6
                    }
                case 0xC0:  // CPY
                    let diff = Int(Y) - Int(memory[Int(addr)])
                    ST &= 124
                    ST |= UInt8(((diff & 0xFF) == 0 ? 2 : 0) | ((diff & 0xFF) & 128) | (diff >= 0 ? 1 : 0))
                case 0xE0:  // CPX
                    let diff = Int(X) - Int(memory[Int(addr)])
                    ST &= 124
                    ST |= UInt8(((diff & 0xFF) == 0 ? 2 : 0) | ((diff & 0xFF) & 128) | (diff >= 0 ? 1 : 0))
                case 0xA0:  // LDY
                    Y = memory[Int(addr)]
                    ST &= 125
                    ST |= UInt8((Y == 0 ? 2 : 0) | (Y & 128))
                case 0x80:  // STY
                    memory[Int(addr)] = Y
                    storadd = addr
                default: break
                }
            }
        }

        PC = PC &+ 1
        PC &= 0xFFFF
        return 0
    }
}
