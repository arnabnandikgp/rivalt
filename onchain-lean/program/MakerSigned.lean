import MakerEntered

namespace Program.MakerSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid len count : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
open BankWire MakerGuard MakerRoute MakerWire
open BankTable (descriptor)
variable (h : Context s p xs len e keys)

open MakerEntered

def Accept (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) :=
  BankAlias.Distinct keys xs.length ∧
    ∃ out, publish e (message s p xs len) (BankTable.records s p xs) = some out

def Update (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : MakerRule.Env) :=
  MakerRule.authorized e (row s p xs 0) (row s p xs 1) = true ∧
    current e (terms (message s p xs len)) (row s p xs 1) (row s p xs 2) = true

abbrev fault (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : MakerRule.Env) :=
  MakerDecision.error e (row s p xs 0) (row s p xs 1) (row s p xs 2)
    (terms (message s p xs len))

abbrev Effect (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) :=
  MakerCommit.Result s post (data (accPtr p xs 2)) e (terms (message s p xs len))
    (row s p xs 1) (row s p xs 2)

theorem rows (three : xs.length = 3) :
    BankTable.records s p xs = [row s p xs 0,row s p xs 1,row s p xs 2] := by
  rw [BankTable.records,three]
  rfl

theorem request (three : xs.length = 3) :
    (∃ out, publish e (message s p xs len) (BankTable.records s p xs) = some out) ↔
      Select s p len xs ∧ Prepared s p xs len e ∧ Update s p xs len e := by
  rw [rows three]
  simp only [publish,Select,Prepared,Update,Ready,valid,MakerRule.authorized,
    Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,show (UInt64.ofNat xs.length).toNat = 3 by
      rw [three];rfl]
  have size : (message s p xs len).length = len.toNat := BankWire.length ..
  split <;> grind

include h

theorem decision :
    Accept s p xs len e keys ↔ xs.length = 3 ∧ BankOriginal.Unique xs ∧
      Select s p len xs ∧ Prepared s p xs len e ∧ Update s p xs len e := by
  rw [Accept,← BankAlias.distinct h.serial]
  constructor
  · rintro ⟨orig,out,accepted⟩
    have hit := MakerRule.exact.mp accepted
    obtain ⟨who,b,a,eq,_⟩ := hit
    have three : xs.length = 3 := by
      rw [← BankTable.count (s := s) (p := p),eq];rfl
    exact ⟨three,orig,(request three).mp ⟨out,accepted⟩⟩
  · rintro ⟨three,orig,valid⟩
    exact ⟨orig,(request three).mpr valid⟩

end Program.MakerSigned
