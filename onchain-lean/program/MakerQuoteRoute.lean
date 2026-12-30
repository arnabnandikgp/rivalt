import MakerQuoteRead

namespace Program.MakerQuoteRoute
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerDynamic BankWire
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}

def prepare (book acc pid len count : Ptr) : SolanaM Unit := do
  MakerPublish.book book pid
  MakerPublish.price acc book pid
  SolanaM.require (len >= 142) Err.invalidInstructionData
  SolanaM.require (count == 2) 6000

abbrev gate (p len : Ptr) (xs : List SerializedAccSpec) :=
  prepare (accPtr p xs 0) (accPtr p xs 1)
    (OwnerPair.program p xs len) len (UInt64.ofNat xs.length)
abbrev update (p : Ptr) (xs : List SerializedAccSpec) :=
  MakerQuote.read (data (accPtr p xs 0)) (data (accPtr p xs 1)) (OwnerPair.message p xs)
def Select (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) :=
  8 ≤ len.toNat ∧ (message s p xs len).take 8 = MakerQuoteRule.selector

variable (wire : ValidSerializedInput s p xs len)
include wire

theorem small (few : xs.length < 2) :
    MakerQuote.entry p s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 2) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,MakerRoute.countEq wire]
    exact Nat.not_le.mpr few
  rw [MakerQuote.entry,MakerClock.bind (MakerRoute.num wire),decide_eq_false no]
  rfl

theorem enough (many : 2 ≤ xs.length) :
    SolanaM.require (decide (UInt64.ofNat xs.length ≥ 2)) Err.notEnoughAccountKeys s =
      .ok () s := by
  apply (require_ok_iff ..).mpr
  rw [decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,MakerRoute.countEq wire]
  exact ⟨many,rfl⟩

theorem route (many : 2 ≤ xs.length) :
    MakerQuote.entry p s = (do
      SolanaM.require (len >= 8) Err.invalidInstructionData
      Owner.check ((← loadU64 (OwnerPair.message p xs) 0) == 0x7bd59286f76d2a95)
      gate p len xs
      update p xs : SolanaM Unit) s := by
  rw [MakerQuote.entry,MakerClock.bind (MakerRoute.num wire),MakerClock.bind (enough wire many),
    MakerClock.bind (wire.parse2_valid many)]
  simp only [gate,prepare,GovernRole.assoc]

theorem select (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (width : 8 ≤ len.toNat) :
    s.readU64 (OwnerPair.message p xs) = 0x7bd59286f76d2a95 ↔
      (message s p xs len).take 8 = MakerQuoteRule.selector := by
  have im := (BankLayout.instruction wire low).2.1
  exact AccountImage.tagEq im (by rw [message,length];exact width) _

theorem dispatch (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 2 ≤ xs.length)
    (valid : Select s p len xs) :
    MakerQuote.entry p s = (gate p len xs >>= fun _ => update p xs) s := by
  have width : 8 ≤ len := UInt64.le_iff_toNat_le.mpr valid.1
  have tag := (select wire low valid.1).mpr valid.2
  have read : loadU64 (OwnerPair.message p xs) 0 s = .ok 0x7bd59286f76d2a95 s := by
    simp only [loadU64,rawLoadU64,UInt64.add_zero,tag]
  have accept : SolanaM.require (decide (len ≥ 8)) Err.invalidInstructionData s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true width,rfl⟩
  have ok : Owner.check ((0x7bd59286f76d2a95:Ptr) == 0x7bd59286f76d2a95) s = .ok () s := rfl
  rw [route wire many,MakerClock.bind accept,MakerClock.bind read,MakerClock.bind ok]

theorem wrong (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat) (many : 2 ≤ xs.length)
    (bad : ¬Select s p len xs) : ∃ c, MakerQuote.entry p s = .err c s := by
  rw [route wire many]
  by_cases width : len ≥ 8
  · have fit : 8 ≤ len.toNat := UInt64.le_iff_toNat_le.mp width
    have no : s.readU64 (OwnerPair.message p xs) ≠ 0x7bd59286f76d2a95 :=
      fun eq => bad ⟨fit,(select wire low fit).mp eq⟩
    refine ⟨Err.invalidAccountData,?_⟩
    simp only [Bind.bind,SolanaM.bind,decide_eq_true width,SolanaM.require,ite_true,SolanaM.pure,
      loadU64,rawLoadU64,UInt64.add_zero,beq_eq_false_iff_ne.mpr no,Owner.check]
    rfl
  rw [decide_eq_false width]
  exact ⟨Err.invalidInstructionData,rfl⟩

end Program.MakerQuoteRoute
