import FirmWrite

namespace Program.FirmRun
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}
open FirmWrite

structure Inputs (s : SvmState) (o b ix : Ptr) (actor book : Raw) (msg : Bytes)
    (move : Bool) : Prop where
  who : Address.Stored s o actor.account.key
  record : BytesAt s b book.data
  above : s.stackSp.toNat ≤ b.toNat
  size : book.data.length = 1750
  instruction : BytesAt s ix msg
  high : s.stackSp.toNat ≤ ix.toNat
  length : width move ≤ msg.length

theorem read (h : BytesAt s ix msg) (i : Nat) (fit : i+8 ≤ msg.length) :
    s.readU64 (ix+UInt64.ofNat i) = value msg i := by
  rw [value,← read64 h i fit,UInt64.ofNat_toNat]

def result (s : SvmState) (b : Ptr) (e : Env) (actor book : Raw) (msg : Bytes)
    (move : Bool) : SvmStep Unit :=
  if current e actor book msg move then
    if room book move then .ok () (state s b e book msg move) else .err 6010 s
  else .err 6014 s

theorem revoke (h : Inputs s o b ix actor book msg false) (e : Env) :
    FirmChange.revoke o b ix s = result s b e actor book msg false := by
  have size := h.size
  have owner : AccountImage.KeyAt s (b+42) (key book 42) := AccountImage.asKey h.record 42 (by omega)
  have yes := FundReportInput.same h.who.bytes.data owner
  have seq : s.readU64 (b+114) = word book 114 := OwnerRead.wordAt h.record 114 (by omega)
  have active : s.readU8 (b+186) = byte book 186 := AccountImage.asByte h.record 186 (by omega)
  have gen : s.readU64 (b+106) = word book 106 := OwnerRead.wordAt h.record 106 (by omega)
  have expect : s.readU64 (ix+8) = value msg 8 := read h.instruction 8 h.length
  simp only [FirmChange.revoke,Bind.bind,SolanaM.bind,yes,loadU64,rawLoadU64,loadU8,rawLoadU8,
    seq,active,expect,SolanaM.require,result,current,Bool.false_eq_true,ite_false,
    Bool.and_eq_true,beq_iff_eq]
  have same : ((byte book 186 = 1 ∧ actor.account.key = key book 42) ∧ word book 114 = value msg 8) ↔
      ((byte book 186 = 1 ∧ word book 114 = value msg 8) ∧ actor.account.key = key book 42) :=
    ⟨fun h => ⟨⟨h.1.1,h.2⟩,h.1.2⟩,fun h => ⟨⟨h.1.1,h.2⟩,h.1.2⟩⟩
  by_cases good : (byte book 186 = 1 ∧ word book 114 = value msg 8) ∧ actor.account.key = key book 42
  · rw [ite_eq_left (same.mpr good),ite_eq_left good]
    simp only [SolanaM.pure,gen,counter,room,Bool.and_eq_true,Bool.false_or,
      decide_eq_true_eq]
    by_cases enough : (word book 114).toNat+1 < 2^64 ∧ (word book 106).toNat+1 < 2^64
    · rw [ite_eq_left (And.symm enough),ite_eq_left enough];rfl
    · rw [ite_eq_right (mt And.symm enough),ite_eq_right enough];rfl
  · rw [ite_eq_right (mt same.mp good),ite_eq_right good];rfl

end Program.FirmRun
