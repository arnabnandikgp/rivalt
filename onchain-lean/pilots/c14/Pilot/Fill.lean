import Pilot.Quotes
import LeanSVM.LogData

/-! Test-only schema-7 isolated opening. The bank prepares canonical PDAs,
fresh primary pages, flat positions, three one-lot books, zero funding,
and a 98-atom mark. A successful order takes exactly two one-lot asks.
All balances and products below are bounded by the checked fixture ranges. -/
set_option autoImplicit false
namespace Pilot.Fill
open LeanSVM

abbrev scale : UInt64 := 1000000000000
abbrev high : UInt64 := 0xffffffffffffffff

@[inline] def check (b : Bool) : SolanaM Unit := SolanaM.require b Err.invalidAccountData

@[noinline] def size (a : Ptr) (n : UInt64) : SolanaM Unit := do
  AccountView.requireNonDup a
  check ((← AccountView.dataLen a) == n)

@[noinline] def flat (account record : Ptr) : SolanaM Unit := do
  let position := account + 88
  check (← pubkeyEq (record + 10) (account + 8))
  check ((← loadU8 position 44) == 0 && (← loadU32 position 53) == 0)
  check ((← loadU64 position 57) == 0 && (← loadU64 position 65) == 0 &&
    (← loadU64 position 73) == 0 && (← loadU64 position 129) == 1)
  check ((← loadU64 position 81) == 0 && (← loadU64 position 89) == 0 &&
    (← loadU64 position 97) == 0 && (← loadU64 position 105) == 0 &&
    (← loadU64 position 113) == 0 && (← loadU64 position 121) == 0)
  check ((← loadU32 position 145) == 0 && (← loadU64 position 149) == 0)
  check ((← loadU8 record 81) == 0 && (← loadU64 record 108) == 1)
  let cash ← loadU64 position 45
  check (500 <= cash && cash <= 2000)

@[noinline] def linked (reg book price : Ptr) : SolanaM Unit := do
  let lane := reg + 10552
  let pos := lane + 10528
  check (← pubkeyEq (reg + 166) (pos + 98))
  check (← pubkeyEq (lane + 98) (reg + 8))
  check (← pubkeyEq (lane + 134) (pos + 8))
  check (← pubkeyEq (lane + 166) (book + 8))
  check (← pubkeyEq (lane + 198) (price + 8))
  check (← pubkeyEq (book + 194) (pos + 8))
  check (← pubkeyEq (price + 98) (book + 8))
  flat pos (pos + 10584)

@[noinline] def binding (registration liquidity oracle candidate : Ptr) : SolanaM Unit := do
  linked registration liquidity oracle
  let reg := registration + 88
  let book := liquidity + 88
  let price := oracle + 88
  let lane := reg + 10552
  let id ← loadU32 candidate 0
  check (id == (← loadU32 reg 10) && id == (← loadU32 book 138))
  let epoch ← loadU64 book 182
  check (epoch == (← loadU64 price 42) && (← loadU64 price 50) > 0)
  check ((← loadU64 candidate 4) == (← loadU64 reg 206) &&
    (← loadU64 candidate 12) == epoch && (← loadU64 candidate 20) == epoch &&
    (← loadU64 candidate 28) == (← loadU64 lane 158))
  check ((← loadU8 book 190) == 1 && (← loadU16 book 191) == 800 &&
    (← loadU64 book 193) == 0 && (← loadU64 book 201) == 1 && (← loadU64 book 209) == 0)
  check ((← loadU64 book 225) == 1 && (← loadU8 book 234) == 1 &&
    (← loadU64 book 427) == 1 && (← loadU64 book 435) == 0 && (← loadU64 book 443) == 0)

/-- An unavailable maker has an ask above every admissible price. -/
@[noinline] def ask (registration liquidity oracle candidate clock : Ptr) : SolanaM UInt64 := do
  binding registration liquidity oracle candidate
  let reg := registration + 88
  let price := oracle + 88
  let lane := reg + 10552
  let pos := lane + 10528
  let a ← loadU64 price 58
  check (a >= 97 && a <= 104)
  let limit ← loadU64 lane 142
  let reserved ← loadU64 lane 150
  check (limit == 2 && reserved <= limit)
  if (← loadU8 reg 214) != 1 || (← loadU8 lane 190) != 1 || reserved == limit ||
    (← loadU64 lane 182) != 0 then return 10000
  if (← loadU64 clock 0) - (← loadU64 price 66) > 800 ||
    (← loadU64 clock 32) - (← loadU64 price 74) > 120 then return 10000
  let held ← loadU64 pos 137
  let cash ← loadU64 pos 45
  if !fits cash held 12 (if a < 98 then 98 - a else 0) then return 10000
  return a

/-- Encode the maker request and the expected response from the actual
book and price. Consume the response completely before the next call. -/
@[inline] def request (book price leg : Ptr) : SolanaM Unit := do
  let b := AccountView.dataPtr book
  let p := AccountView.dataPtr price
  storeU64 leg 0 0x7bd59286f76d2a95
  storeU8 leg 8 1
  memcpy (leg + 9) (b + 42) 100
  storeU64 leg 109 (← loadU64 b 182)
  storeU8 leg 117 0
  storeU64 leg 118 1
  storeU64 leg 126 0
  storeU64 leg 134 0
  storeU64 leg 142 (← loadU64 p 50)
  let a ← loadU64 p 58
  storeU64 leg 150 a
  storeU64 leg 158 0
  storeU64 leg 166 a

@[noinline] def quote (lots book price producer : Ptr) : SolanaM Unit := do
  if lots == 0 then return ()
  let leg ← stackAlloc 176
  request book price leg
  let _ ← Quotes.confirm book price producer leg
  return ()

@[inline] def send (buf n : Ptr) : SolanaM Unit := do
  storeU64 buf 0 (buf + 16)
  storeU64 buf 8 n
  sysLogData buf 1

/-- Insert into an empty tick on an already prepared primary page. The
long opens in tick -1, the shorts in tick 0. Both start cohort 1. -/
@[noinline] def insert (p r page : Ptr) (gross fee : UInt64) : SolanaM Unit := do
  let long := fee == 1
  let q := if long then 2 else high
  let side : UInt64 := if long then 0 else 1
  let id := if long then high else 0
  let offset := if long then 63 else 0
  let tailWord := if long then 0 else high
  let cash := (← loadU64 p 45) - fee
  let basis := if long then gross * scale else 0 - gross * scale
  check ((← loadU8 page 14) == side.toUInt8 && (← loadU16 page 15) == (← loadU16 r 79))
  check ((← loadU64 page 17) == id && (← loadU64 page 25) == 1 && (← loadU64 page 33) == 0)
  let cell := page + 41 + offset * 60
  check ((← loadU32 cell 0) == 0 && (← loadU64 cell 4) == 0)
  storeU64 p 45 cash
  storeU64 p 57 q
  storeU64 p 65 basis
  storeU64 p 73 tailWord
  storeU8 r 81 1
  storeU8 r 82 side.toUInt8
  storeU64 r 83 id
  storeU8 r 91 offset.toUInt8
  storeU64 r 92 1
  storeU64 r 100 1
  storeU64 r 108 (← checkedAdd64 (← loadU64 r 108) 1)
  storeU64 page 33 (if long then 0x8000000000000000 else 1)
  storeU32 cell 0 1
  storeU64 cell 4 1
  storeU64 cell 12 q
  storeU64 cell 20 tailWord
  storeU64 cell 28 (basis - cash * scale)
  storeU64 cell 36 high
  storeU64 cell 44 (cash * scale)
  storeU64 cell 52 0
  storeU64 page (3881 + offset * 8) cash
  let buf ← stackAlloc 184
  let e := buf + 16
  storeU64 e 0 0x69ba7d4503072022
  storeU8 e 8 7
  memcpy (e + 9) (r + 42) 32
  storeU32 e 41 0
  storeU16 e 45 (← loadU16 r 79)
  memcpy (e + 47) (r + 10) 32
  storeU64 e 79 (← loadU64 r 108)
  storeU8 e 87 0
  storeU8 e 88 1
  memcpy (e + 89) (r + 82) 26
  memcpy (e + 115) (cell + 12) 48
  send buf 163

@[noinline] def fill (p r : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 160
  let e := buf + 16
  storeU64 e 0 0x5ca2fdcf10884cea
  storeU8 e 8 7
  storeU32 e 9 0
  memcpy (e + 13) (r + 10) 32
  storeU64 e 45 (← loadU64 r 108)
  storeU64 e 53 (← loadU64 p 129)
  memcpy (e + 61) (p + 57) 72
  storeU64 e 133 (← loadU64 p 45)
  send buf 141

@[noinline] def maker (lane : Ptr) : SolanaM Unit := do
  storeU64 lane 182 (← checkedAdd64 (← loadU64 lane 182) 1)
  storeU64 lane 166 (← checkedAdd64 (← loadU64 lane 166) 1)
  fill (lane + 10528) (lane + 21024)

@[inline] def source (out book price : Ptr) : SolanaM Unit := do
  storeU32 out 0 (← loadU32 book 138)
  memcpy (out + 4) (book + 106) 32
  memcpy (out + 36) (price + 8) 32
  storeU8 out 68 0
  storeU64 out 69 (← loadU64 book 182)
  storeU64 out 77 (← loadU64 price 138)

@[inline] def leg (out book price lane lots : Ptr) : SolanaM Unit := do
  storeU32 out 0 (← loadU32 book 138)
  memcpy (out + 4) (book + 106) 32
  storeU64 out 36 lots
  storeU64 out 44 (lots * (← loadU64 price 58))
  storeU64 out 52 (← loadU64 price 50)
  storeU64 out 60 (← loadU64 lane 158)
  storeU64 out 68 (← loadU64 book 182)

@[noinline] def authorized (input nonce kind : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 360
  let e := buf + 16
  storeU64 e 0 0xbb62c9673469dc86
  storeU8 e 8 7
  memcpy (e + 9) (input + 116312) 32
  storeU64 e 41 nonce
  storeU8 e 49 kind.toUInt8
  memcpy (e + 50) (input + 83408) 32
  storeU32 e 82 3
  source (e + 86) (input + 273232) (input + 284104)
  source (e + 171) (input + 440960) (input + 451832)
  source (e + 256) (input + 504384) (input + 515256)
  send buf 341

@[noinline] def route (input ctx kind gross nonce : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 392
  let e := buf + 16
  storeU64 e 0 0x11b7650b7b888bdf
  storeU8 e 8 7
  storeU64 e 9 (← loadU64 ctx 0)
  memcpy (e + 17) (input + 10352) 32
  storeU32 e 49 0
  memcpy (e + 53) (input + 116312) 32
  storeU64 e 85 nonce
  storeU8 e 93 kind.toUInt8
  storeU8 e 94 1
  storeU64 e 95 2
  storeU64 e 103 gross
  storeU64 e 111 1
  storeU64 e 119 (gross + 1)
  storeU64 e 127 (← loadU64 (input + 52088) 230)
  storeU64 e 135 (← loadU64 (input + 73072) 52)
  storeU32 e 143 3
  leg (e + 147) (input + 273232) (input + 284192) (input + 137440) (← loadU64 ctx 40)
  leg (e + 223) (input + 440960) (input + 451920) (input + 305168) (← loadU64 ctx 48)
  leg (e + 299) (input + 504384) (input + 515344) (input + 472896) (← loadU64 ctx 56)
  send buf 375

@[noinline] def authorize (input ix ctx : Ptr) : SolanaM UInt64 := do
  let tag ← loadU64 ix 0
  let explicit := tag == 0x1756ed8c79510ef6
  check (explicit || tag == 0xc224207d7fa51823)
  check (← AccountView.isSigner (input + 8))
  check (← pubkeyEq (input + 16) ((input + 93888) + 42))
  check (← pubkeyEq (input + 10352) ((input + 93888) + 10))
  check (← pubkeyEq (input + 93808) ((input + 116392) + 10))
  check (← pubkeyEq (input + 31192) ((input + 52088) + 43))
  SolanaM.require (← pubkeyEq (ix + 8) ((input + 20856) + 42)) 6025
  SolanaM.require ((← loadU8 ix 40) == 7 && (← loadU16 ix 41) == (← loadU16 (input + 20856) 74)) 6025
  SolanaM.require ((← loadU32 ix 43) == 0 && (← loadU8 ix 47) == 1 &&
    (← loadU64 ix 48) == 2 && (← loadU32 ix 120) == 3) 6025
  SolanaM.require ((← loadU64 ix 72) == (← loadU64 (input + 93888) 101) &&
    (← loadU64 ix 80) == (← loadU64 (input + 105928) 108) &&
    (← loadU64 ix 88) == (← loadU64 (input + 116392) 129) &&
    (← loadU64 ix 96) == (← loadU64 (input + 105928) 116)) 6025
  let slot ← loadU64 ctx 0
  let now ← loadU64 ctx 32
  SolanaM.require (slot < (← loadU64 ix 104) && now < (← loadU64 ix 112)) 6025
  check ((← loadU64 (input + 52088) 135) == 98000000 && (← loadU64 (input + 52088) 143) == 0 &&
    (← loadU16 (input + 52088) 177) == 1000 && (← loadU16 (input + 73072) 50) == 200)
  check ((← loadU64 (input + 52088) 181) == 0 && (← loadU64 (input + 52088) 189) == 0 &&
    now < (← loadU64 (input + 52088) 205) && (← loadU8 (input + 52088) 213) == 0)
  check ((← loadU8 (input + 93888) 82) == 0 && (← loadU64 (input + 93888) 154) == 0)
  flat (input + 116304) (input + 105928)
  return if explicit then 1 else 0

@[inline] def takeA (a b c : UInt64) : UInt64 := if a > b && a > c then 0 else 1
@[inline] def takeB (a b c : UInt64) : UInt64 := if b >= a && b > c then 0 else 1
@[inline] def cost (a b c x y : UInt64) : UInt64 := x * a + y * b + (2 - x - y) * c

/-- Each book has capacity one. The largest eligible ask is the omitted
leg, breaking ties in favor of earlier pairs. Explicit uses only signed lots. -/
@[noinline] def choose (input ix ctx kind : Ptr) : SolanaM UInt64 := do
  let a ← ask (input + 126800) (input + 273144) (input + 284104) (ix + 124) ctx
  let b ← ask (input + 294528) (input + 440872) (input + 451832) (ix + 168) ctx
  let c ← ask (input + 462256) (input + 504296) (input + 515256) (ix + 212) ctx
  let ex ← loadU64 ix 160
  let ey ← loadU64 ix 204
  let ez ← loadU64 ix 248
  let strict := kind == 0
  if strict then
    SolanaM.require (ex == 0 && ey == 0 && ez == 0) 6025
  else
    SolanaM.require (ex <= 1 && ey <= 1 && ez <= 1 && ex + ey + ez == 2) 6025
  let x := if strict then takeA a b c else ex
  let y := if strict then takeB a b c else ey
  let z := 2 - x - y
  let gross := cost a b c x y
  let fee := routeFee gross
  SolanaM.require (gross <= 208 && accepts gross 0 fee (← loadU64 ix 64) (← loadU64 ix 56)) 6026
  let cash ← loadU64 (input + 116392) 45
  let held ← loadU64 (input + 116392) 137
  let loss := if gross > 196 then gross - 196 else 0
  SolanaM.require (fits cash held fee (20 + loss)) 6026
  -- Schema 7 requires a live order witness for reserved cash. This flat
  -- pilot accepts no live orders. Only selected positions move membership.
  SolanaM.require (held == 0 && (x == 0 || (← loadU64 (input + 147968) 137) == 0) &&
    (y == 0 || (← loadU64 (input + 315696) 137) == 0) &&
    (z == 0 || (← loadU64 (input + 483424) 137) == 0)) 6012
  storeU64 ctx 40 x
  storeU64 ctx 48 y
  storeU64 ctx 56 z
  return gross

@[noinline] def commit (input ctx kind gross nonce : Ptr) : SolanaM Unit := do
  let x ← loadU64 ctx 40
  let y ← loadU64 ctx 48
  let z ← loadU64 ctx 56
  insert (input + 116392) (input + 105928) (input + 525768) gross 1
  if x != 0 then insert (input + 147968) (input + 158464) (input + 540504) (← loadU64 (input + 284192) 58) 0
  if y != 0 then insert (input + 315696) (input + 326192) (input + 555240) (← loadU64 (input + 451920) 58) 0
  if z != 0 then insert (input + 483424) (input + 493920) (input + 569976) (← loadU64 (input + 515344) 58) 0
  storeU64 (input + 93888) 101 (← checkedAdd64 (← loadU64 (input + 93888) 101) 1)
  storeU64 (input + 105928) 116 (← checkedAdd64 nonce 1)
  if x != 0 then maker (input + 137440)
  if y != 0 then maker (input + 305168)
  if z != 0 then maker (input + 472896)
  storeU64 (input + 83488) 43 (← checkedAdd64 (← loadU64 (input + 83488) 43) 1)
  storeU64 (input + 83488) 51 (← checkedAdd64 (← loadU64 (input + 83488) 51) 1)
  fill (input + 116392) (input + 105928)
  authorized input nonce kind
  route input ctx kind gross nonce

-- Offsets are the cumulative serialized strides, starting after the
-- account count. Require the entire fixed shape before reading the payload.
def entry (input : Ptr) : SolanaM Unit := do
  SolanaM.require ((← Input.numAccounts input) == 38) 6022
  size (input + 8) 0
  size (input + 10344) 82
  size (input + 20768) 76
  size (input + 31184) 83
  size (input + 41608) 51
  size (input + 52000) 243
  size (input + 62584) 64
  size (input + 72984) 76
  size (input + 83400) 59
  size (input + 93800) 1698
  size (input + 105840) 124
  size (input + 116304) 157
  size (input + 126800) 215
  size (input + 137352) 191
  size (input + 147880) 157
  size (input + 158376) 124
  size (input + 168840) 36
  size (input + 179216) 83589
  size (input + 273144) 619
  size (input + 284104) 82
  size (input + 294528) 215
  size (input + 305080) 191
  size (input + 315608) 157
  size (input + 326104) 124
  size (input + 336568) 36
  size (input + 346944) 83589
  size (input + 440872) 619
  size (input + 451832) 82
  size (input + 462256) 215
  size (input + 472808) 191
  size (input + 483336) 157
  size (input + 493832) 124
  size (input + 504296) 619
  size (input + 515256) 82
  size (input + 525680) 4393
  size (input + 540416) 4393
  size (input + 555152) 4393
  size (input + 569888) 4393
  check ((← loadU64 input 584624) == 256)
  let ix := input + 584632
  let ctx ← stackAlloc 64
  check ((← getClock ctx) == 0)
  let kind ← authorize input ix ctx
  let gross ← choose input ix ctx kind
  let nonce ← loadU64 ix 96
  quote (← loadU64 ctx 40) (input + 273144) (input + 284104) (input + 168840)
  quote (← loadU64 ctx 48) (input + 440872) (input + 451832) (input + 336568)
  quote (← loadU64 ctx 56) (input + 504296) (input + 515256) (input + 168840)
  commit input ctx kind gross nonce

end Pilot.Fill
