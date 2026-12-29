import MakerCommit

namespace Program.MakerChecks
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}

variable {owner updater : Bool} {expiry ask seen : Ptr}

def allowed (owner updater : Bool) (slot expiry epoch prev ask seen anchor time : Ptr) :=
  (owner = true ∨ (updater = true ∧ slot.toNat < expiry.toNat)) ∧
    epoch.toNat = ask.toNat ∧ prev.toNat = seen.toNat ∧
    time.toNat < 2^63 ∧ 0 < anchor.toNat ∧ anchor.toNat ≤ 1000000 ∧ prev.toNat < 2^64-1

def fault (owner updater : Bool) (slot expiry epoch prev ask seen anchor time : Ptr) : Option Ptr :=
  if owner || (updater && slot < expiry) then
    if epoch == ask && prev == seen then
      if time < 0x8000000000000000 && 0 < anchor && anchor ≤ 1000000 then
        if prev != 0xffffffffffffffff then none else some 6003
      else some 6004
    else some 6003
  else some 6002

theorem ok : fault owner updater slot expiry epoch prev ask seen anchor time = none ↔
    allowed owner updater slot expiry epoch prev ask seen anchor time := by
  have bound := prev.toNat_lt
  simp [fault,allowed,UInt64.lt_iff_toNat_lt,UInt64.le_iff_toNat_le,← UInt64.toNat_inj]
  <;> grind

theorem signed (clock : time.toBitVec.toInt = e.unix) :
    (time.toNat < 2^63 ↔ 0 ≤ e.unix ∧ e.unix < 2^63) ∧
    (time.toNat < 2^63 → e.unix.toNat = time.toNat) := by
  rw [← clock,BitVec.toInt_eq_toNat_cond,UInt64.toNat_toBitVec]
  have := time.toNat_lt
  split <;> omega

theorem decision (signer : who.signer = true)
    (timeEq : time.toBitVec.toInt = e.unix)
    (expiryEq : expiry.toNat = Wire.read b.data 174 8)
    (epochEq : epoch.toNat = Wire.read b.data 182 8)
    (prevEq : prev.toNat = Wire.read a.data 50 8)
    (askEq : ask.toNat = q.epoch) (seenEq : seen.toNat = q.previous)
    (anchorEq : anchor.toNat = q.anchor) :
    allowed (who.account.key == key b 10) (who.account.key == key b 142) e.slot expiry
      epoch prev ask seen anchor time ↔ authorized e who b = true ∧ current e q b a = true := by
  simp only [MakerRule.authorized,current,allowed,signer,expiryEq,epochEq,prevEq,askEq,seenEq,anchorEq,
    (signed timeEq).1,Bool.and_eq_true,Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq]
  grind

theorem words (timeEq : time.toBitVec.toInt = e.unix)
    (askEq : ask.toNat = q.epoch) (seenEq : seen.toNat = q.previous)
    (anchorEq : anchor.toNat = q.anchor)
    (ok : allowed owner updater e.slot expiry epoch prev ask seen anchor time) :
    MakerStore.bytes epoch (prev+1) anchor e.slot time = body e q := by
  obtain ⟨_,first,second,lt,_,_,limit⟩ := ok
  have next : (prev+1).toNat = prev.toNat+1 := u64_add_ofNat_toNat_noWrap (k := 1) (by omega)
  rw [MakerStore.bytes,body,next,first,second,askEq,seenEq,anchorEq,(signed timeEq).2 lt]

end Program.MakerChecks
