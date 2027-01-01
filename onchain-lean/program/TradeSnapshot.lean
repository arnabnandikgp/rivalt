import PlacePosition
import Activate

/-! Current risk entry, shared by the two placement paths. The account
loader supplies the active market state, the risk entry and the clock.
A restricted snapshot still has a price. Admission applies its own rule. -/
namespace Program.TradeSnapshot
open LeanSVM

@[noinline] def profile (st risk : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 risk 8) == 7) 6004
  let kind ← loadU8 risk 10
  SolanaM.require ((kind == 1 || kind == 2) && (← loadU64 risk 230) > 0 &&
    (← loadU64 risk 169) == (← loadU64 st 42)) 6018

@[noinline] def current (risk slot now : Ptr) : SolanaM Unit := do
  let seen ← loadU64 risk 119
  let time ← loadU64 risk 127
  SolanaM.require (now < 0x8000000000000000 && Fund.fresh seen time slot now 4000 600) 6018
  SolanaM.require (Fund.signedLess now (← loadU64 risk 205)) 6019
  let status ← loadU8 risk 213
  SolanaM.require (status <= 2 && (← loadU64 risk 214) > 0 &&
    (status == 0 || (← loadU64 risk 222) > 0)) 6020

@[noinline] def limits (a : Ptr) : SolanaM Unit := do
  let price ← loadU64 a 135
  let hi ← loadU64 a 143
  SolanaM.require (Activate.inRange price hi 0xc69b5a63f9a49c2c 0x8637bd05af6) 6010
  let initial ← loadU16 a 177
  let maintenance ← loadU16 a 179
  SolanaM.require (hi == 0 && price > 0 && price <= 1000000000000000 &&
    Activate.inRange (← loadU64 a 181) (← loadU64 a 189) 0x35c9adc5dea00000 0x36 &&
    maintenance < 10000 && maintenance <= initial && initial <= 10000) 6007

@[noinline] def verify (st risk slot now : Ptr) : SolanaM Unit := do
  profile st risk
  current risk slot now
  limits risk

end Program.TradeSnapshot
