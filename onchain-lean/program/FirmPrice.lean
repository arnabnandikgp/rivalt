import FirmRun

namespace Program.FirmPrice
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open FirmRun

def live (active : UInt8) (seq expected : Ptr) (owner updater : Bool)
    (slot endSlot time endTime lo anchor hi : Ptr) :=
  active == 1 && seq == expected && (owner || updater) && slot < endSlot &&
  (endTime ^^^ 0x8000000000000000) > (time ^^^ 0x8000000000000000) &&
  lo ≤ anchor && anchor ≤ hi

def store (s : SvmState) (b seq anchor slot time : Ptr) :=
  (((s.writeU64 (b+114) (seq+1)).writeU64 (b+130) anchor).writeU64 (b+154) slot).writeU64
    (b+162) time

def finish (b seq anchor slot time : Ptr) (good : Bool) : SolanaM Unit := do
  SolanaM.require good 6014
  SolanaM.require (seq != 0xffffffffffffffff) 6010
  storeU64 b 114 (seq+1)
  storeU64 b 130 anchor
  storeU64 b 154 slot
  storeU64 b 162 time

theorem finishStep (s : SvmState) (b seq anchor slot time : Ptr) (good : Bool) :
    finish b seq anchor slot time good s =
      if good then
        if seq != 0xffffffffffffffff then .ok () (store s b seq anchor slot time)
        else .err 6010 s
      else .err 6014 s := by
  cases good
  · rfl
  simp only [finish,Bind.bind,SolanaM.bind,SolanaM.require,ite_true,SolanaM.pure]
  by_cases h : (seq != 0xffffffffffffffff) = true
  · simp only [h,ite_true,SolanaM.pure,storeU64,rawStoreU64,store]
  · simp only [h,Bool.false_eq_true,ite_false,SolanaM.fail]

theorem loaded {own upd : Bool}
    (first : pubkeyEq o (b+42) s = .ok own s) (second : pubkeyEq o (b+74) s = .ok upd s) :
    FirmChange.price o b ix clk s =
      if live (s.readU8 (b+186)) (s.readU64 (b+114)) (s.readU64 (ix+8)) own upd
        (s.readU64 clk) (s.readU64 (b+170)) (s.readU64 (clk+32)) (s.readU64 (b+178))
        (s.readU64 (b+138)) (s.readU64 (ix+16)) (s.readU64 (b+146)) then
        if s.readU64 (b+114) != 0xffffffffffffffff then
          .ok () (store s b (s.readU64 (b+114)) (s.readU64 (ix+16))
            (s.readU64 clk) (s.readU64 (clk+32)))
        else .err 6010 s
      else .err 6014 s := by
  have wordAt (p i : Ptr) : loadU64 p i s = .ok (s.readU64 (p+i)) s := rfl
  have sl : loadU64 clk 0 s = .ok (s.readU64 clk) s := by
    rw [wordAt,UInt64.add_zero]
  have flag : loadU8 b 186 s = .ok (s.readU8 (b+186)) s := rfl
  rw [← finishStep,FirmChange.price,MakerClock.bind first,MakerClock.bind second,
    MakerClock.bind sl,MakerClock.bind (wordAt clk 32),MakerClock.bind (wordAt b 114),
    MakerClock.bind (wordAt ix 8),MakerClock.bind (wordAt ix 16),MakerClock.bind (wordAt b 178),
    MakerClock.bind flag,MakerClock.bind (wordAt b 170),MakerClock.bind (wordAt b 138),
    MakerClock.bind (wordAt b 146)]
  rfl

theorem agrees :
    live (byte book 186) (word book 114) (value msg 8)
      (actor.account.key == key book 42) (actor.account.key == key book 74)
      e.slot (word book 170) e.time (word book 178) (word book 138) (value msg 16)
      (word book 146) = current e actor book msg true := by
  apply Bool.eq_iff_iff.mpr
  simp only [live,current,ite_true,Bool.and_eq_true,decide_eq_true_eq,OwnerDelegate.signedOrder,and_assoc]

theorem valid (x : Raw) : (word x 114 != 0xffffffffffffffff) = room x true := by
  apply Bool.eq_iff_iff.mpr
  simp only [counter,room,Bool.and_eq_true,Bool.true_or,and_true,decide_eq_true_eq]

theorem price (h : Inputs s o b ix actor book msg true)
    (clock : ObserveTime.Values s clk ⟨e.slot.toNat,e.time.toBitVec.toInt⟩) :
    FirmChange.price o b ix clk s = result s b e actor book msg true := by
  have size := h.size
  have width : 24 ≤ msg.length := h.length
  have first : AccountImage.KeyAt s (b+42) (key book 42) := AccountImage.asKey h.record 42 (by omega)
  have second : AccountImage.KeyAt s (b+74) (key book 74) := AccountImage.asKey h.record 74 (by omega)
  have seq : s.readU64 (b+114) = word book 114 := OwnerRead.wordAt h.record 114 (by omega)
  have active : s.readU8 (b+186) = byte book 186 := AccountImage.asByte h.record 186 (by omega)
  have low : s.readU64 (b+138) = word book 138 := OwnerRead.wordAt h.record 138 (by omega)
  have high : s.readU64 (b+146) = word book 146 := OwnerRead.wordAt h.record 146 (by omega)
  have expiry : s.readU64 (b+170) = word book 170 := OwnerRead.wordAt h.record 170 (by omega)
  have untilTime : s.readU64 (b+178) = word book 178 := OwnerRead.wordAt h.record 178 (by omega)
  have expect : s.readU64 (ix+8) = value msg 8 := FirmRun.read h.instruction 8 (by omega)
  have anchor : s.readU64 (ix+16) = value msg 16 := FirmRun.read h.instruction 16 width
  have sl : s.readU64 clk = e.slot := UInt64.toNat_inj.mp clock.slot
  have tm : s.readU64 (clk+32) = e.time := by
    have eq : (s.readU64 (clk+32)).toBitVec.toInt = e.time.toBitVec.toInt := clock.now
    have same := congrArg (BitVec.ofInt 64) eq
    simp only [BitVec.ofInt_toInt] at same
    exact UInt64.toBitVec_inj.mp same
  rw [loaded (FundReportInput.same h.who.bytes.data first) (FundReportInput.same h.who.bytes.data second),
    seq,active,low,high,expiry,untilTime,expect,anchor,sl,tm,agrees,valid]
  rfl

end Program.FirmPrice
