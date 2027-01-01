import MakerShape

namespace Program.MakerLifetime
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
open MakerEntered MakerSigned

open MakerShape (Valid Limits limits)

/-- Quote eligibility has additional conditions. This is its age check. -/
def Fresh (b a : Raw) (atSlot : Nat) (atTime : Int) :=
  Wire.read a.data 66 8 ≤ atSlot ∧
    atSlot - Wire.read a.data 66 8 ≤ Wire.read b.data 191 2 ∧
    0 ≤ atTime - RiskWire.signed a.data 74 8 ∧ atTime - RiskWire.signed a.data 74 8 ≤ 120

def Window (e : MakerRule.Env) (b a : Raw) :=
  Fresh b a e.slot.toNat e.unix ∧
  ∀ slot now, Fresh b a slot now →
    e.slot.toNat ≤ slot ∧ slot ≤ e.slot.toNat+800 ∧ e.unix ≤ now ∧ now ≤ e.unix + 120

theorem window (valid : Limits b) (clock : e.unix < 2^63)
    (sl : Wire.read a.data 66 8 = e.slot.toNat) (tm : (Wire.read a.data 74 8 : Int) = e.unix) :
    Window e b a := by
  have limit := valid.1
  have time : RiskWire.signed a.data 74 8 = e.unix := by
    rw [RiskWire.signed,ite_eq_left (by omega),tm]
  simp only [Window,Fresh,time,sl]
  constructor
  · omega
  · intro slot now fresh
    omega

include h

theorem inherited (op : MakerPublish.entry p s = .ok () post) :
    row post p xs 1 = row s p xs 1 ∧
    (Valid (row s p xs 1).data 190 →
      Valid (row post p xs 1).data 190 ∧ Limits (row post p xs 1) ∧
      Window e (row post p xs 1) (row post p xs 2)) := by
  have proof := MakerComplete.complete h
  rw [op,MakerComplete.Receipt] at proof
  obtain ⟨yes,matched,changed⟩ := proof
  obtain ⟨three,_,_,_,update⟩ := (decision h).mp yes
  have book : row post p xs 1 = row s p xs 1 := matched.1.sameRecord _ (by omega)
    (by unfold MakerReadback.Writes;decide)
  have valid := update.2
  simp only [current,Bool.and_eq_true,decide_eq_true_eq] at valid
  have clock : e.unix < 2^63 := valid.1.1.2
  obtain ⟨_,_,_,_,_,_,_,_,sl,tm⟩ := changed
  rw [book]
  exact ⟨rfl,fun shape => ⟨shape,limits shape,window (limits shape) clock sl tm⟩⟩

end Program.MakerLifetime
