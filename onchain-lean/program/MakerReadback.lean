import MakerOutcome
import BankOwnerNames

namespace Program.MakerReadback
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

def Writes (i : Nat) := i = 2

def Balances (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  ∀ i, i < xs.length → post.readU64 (accPtr p xs i+ABI.accLamportsOffset) =
    s.readU64 (accPtr p xs i+ABI.accLamportsOffset)

theorem only (three : xs.length = 3) (effect : Effect s post p xs len e) :
    BankRegion.Only s post p xs Writes := by
  intro j hi no
  apply effect.frame _ hi
  rw [row,BankTable.size]
  exact no 2 (by omega) rfl

theorem balances (tab : BankTable.Table s p xs len)
    (keep : BankRetain.Preserved s post p xs len Writes) : Balances s post p xs := by
  intro i hi
  have orig := tab.original i hi
  exact (BankOwnerNames.balance keep.serialized (BankTable.member hi) orig).trans
    (BankOwnerNames.balance tab.wire (BankTable.member hi) orig).symm

theorem price (effect : Effect s post p xs len e) (width : 82 ≤ (row s p xs 2).data.length) :
    row post p xs 2 = revised e (terms (message s p xs len)) (row s p xs 2) := by
  have words := BankWire.readback _ _ _ effect.image
  rw [(MakerRule.stored _ _ _ width).1,row,BankTable.size] at words
  exact congrArg (fun bs => {row s p xs 2 with data := bs}) words

def Matches (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) :=
  BankRetain.Preserved s post p xs len Writes ∧ Balances s post p xs ∧
  publish e (message s p xs len) (BankTable.records s p xs) =
    some (BankTable.records post p xs,[event e (terms (message s p xs len)) (row s p xs 1)]) ∧
  traceOf post = traceOf (OwnerTriple.logged s [event e (terms (message s p xs len)) (row s p xs 1)])

include h

theorem readback (yes : Accept s p xs len e keys) (effect : Effect s post p xs len e) :
    Matches s post p xs len e := by
  obtain ⟨three,orig,_,ready,_⟩ := (decision h).mp yes
  have tab : BankTable.Table s p xs len := ⟨h.input.wire,h.input.low,orig⟩
  have keep := BankRetain.preserve tab (only three effect)
  have actor : row post p xs 0 = row s p xs 0 := keep.sameRecord 0 (by omega) (by unfold Writes;decide)
  have book : row post p xs 1 = row s p xs 1 := keep.sameRecord 1 (by omega) (by unfold Writes;decide)
  have image := price effect (MakerGuard.size ready).2
  refine ⟨keep,balances tab keep,?_,effect.eventLog⟩
  obtain ⟨out,hit⟩ := yes.2
  rw [rows three,publish] at hit
  rw [rows three,rows three,publish,actor,book,image]
  split at hit
  · next good => rw [ite_eq_left good];rfl
  · cases hit

end Program.MakerReadback
