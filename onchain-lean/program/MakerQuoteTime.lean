import MakerQuoteIdentity

namespace Program.MakerQuoteTime
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteInput (Input)
variable {s : SvmState} {p a ix clk : Ptr} {b r : Raw} {msg : Bytes} {e : MakerRule.Env}

def fresh (slot atSlot time atTime ttl : Ptr) :=
  slot ≥ atSlot && slot-atSlot ≤ ttl &&
  (time ^^^ 0x8000000000000000) ≥ (atTime ^^^ 0x8000000000000000) &&
  time-atTime ≤ 120

theorem age (slot atSlot time atTime ttl : Ptr) :
    fresh slot atSlot time atTime ttl = true ↔
      atSlot.toNat ≤ slot.toNat ∧ slot.toNat ≤ atSlot.toNat + ttl.toNat ∧
      atTime.toBitVec.toInt ≤ time.toBitVec.toInt ∧ time.toBitVec.toInt ≤ atTime.toBitVec.toInt+120 := by
  have a := atSlot.toNat_lt
  have t := time.toNat_lt
  have w := atTime.toNat_lt
  have low := slot.toNat_lt
  have bias := OwnerDelegate.bias time
  have before := OwnerDelegate.bias atTime
  simp only [fresh,Bool.and_eq_true,decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,
    UInt64.toNat_sub,show (120:Ptr).toNat = 120 by rfl]
  simp only [BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec] at bias before ⊢
  split <;> split <;> omega

def current (s : SvmState) (p a ix : Ptr) :=
  s.readU64 (a+50) != 0 && s.readU64 (ix+109) == s.readU64 (p+182) &&
    s.readU64 (a+42) == s.readU64 (p+182)

def recent (s : SvmState) (p a clk : Ptr) :=
  fresh (s.readU64 clk) (s.readU64 (a+66)) (s.readU64 (clk+32))
    (s.readU64 (a+74)) (s.readU16 (p+191)).toUInt64

theorem live (h : Input s p a ix b r msg)
    (v : ObserveTime.Values s clk ⟨e.slot.toNat,e.unix⟩) :
    (current s p a ix && recent s p a clk) = true ↔ MakerQuoteRule.live e msg b r = true := by
  have len := h.size
  have price := h.priceSize
  have width := h.width
  have now : (s.readU64 clk).toNat = e.slot.toNat := v.slot
  have unix : (s.readU64 (clk+32)).toBitVec.toInt = e.unix := v.now
  have time : (s.readU64 (a+74)).toBitVec.toInt = RiskWire.signed r.data 74 8 :=
    OwnerDelegate.signedRead (read64 h.price 74 price)
  simp only [Bool.and_eq_true,recent,age,current,MakerQuoteRule.live,bne_iff_ne,beq_iff_eq,
    decide_eq_true_eq,Ne,← UInt64.toNat_inj,show (0:Ptr).toNat = 0 by rfl,
    UInt16.toNat_toUInt64,now,unix,time,and_assoc]
  erw [read64 h.price 50 (by omega),read64 h.args.image 109 (by omega),read64 h.book 182 (by omega),
    read64 h.price 42 (by omega),read64 h.price 66 (by omega),OwnerRead.read16 h.book 191 (by omega)]

end Program.MakerQuoteTime
