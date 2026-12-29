import BankSpend

namespace Program.BankMoveEffect
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Rivalt.Risk AttachmentRisk OwnerMove
variable {m c parent child o : Raw} {r : Runtime} {n : UInt64} {dir : Bool} {now : RiskWire.Clock}
    {es : List Bytes}

def available (m c : Raw) (dir : Bool) := if dir then word m 83 else word c 45
def receiving (m c : Raw) (dir : Bool) := if dir then word c 45 else word m 83

def allowed (r : Runtime) (o m c : Raw) (n : UInt64) (dir : Bool) :=
  OwnerContract.Child r o m c ∧ OwnerContract.Clear m ∧ OwnerFrame.Unencumbered c.data 53 ∧
    BankSpend.funded (available m c dir) (receiving m c dir) n ∧ BankPolicy.room m

theorem specification :
    (∃ z, OwnerContract.Moved r now o m c n dir z) ↔ allowed r o m c n dir := by
  rw [allowed,BankSpend.fits,BankPolicy.revision]
  constructor
  · rintro ⟨_,auth,clear,empty,l,t,seq,paid,rev,_⟩
    exact ⟨auth,clear,(OwnerFrame.position _).mp empty,⟨l,t,paid⟩,seq,rev⟩
  rintro ⟨auth,clear,empty,⟨l,t,paid⟩,seq,rev⟩
  exact ⟨_,auth,clear,(OwnerFrame.position _).mpr empty,l,t,seq,paid,rev,rfl⟩

def neutral (m c : Raw) :=
  OwnerContract.Clear m ∧ OwnerFrame.Unencumbered c.data 53 ∧
  (∀ book, Portfolio.capacity (word m 83).toNat (word m 91).toNat (rows book m) = (word m 83).toNat) ∧
  (∀ book id, total book m id lots = 0 ∧ total book m id marked = 0 ∧ total book m id contribution = 0) ∧
  (Release.leg c).q = 0 ∧ ∀ price index rate, claim (Release.leg c) price index = 0 ∧
    health (Release.leg c) (word c 45).toNat price index rate = ((word c 45).toNat : Int)*10000

theorem risk (clear : OwnerContract.Clear m) (empty : OwnerContract.Flat c) : neutral m c := by
  have free := (OwnerFrame.position _).mp empty
  have ⟨q,b,k,t,f,_⟩ := free
  have leg : Release.leg c = ⟨0,0,0,0,0⟩ := by
    simp only [Release.leg,BankFlat.zero q,BankFlat.zero b,BankFlat.zero k,
      BankFlat.zero t,BankFlat.zero f]
  exact ⟨clear,free,BankSpend.flat clear,BankSpend.markets clear,by rw [leg],
    fun _ _ _ => by simp [leg,health,claim]⟩

structure Effect (m c parent child : Raw) (n : UInt64) (dir : Bool) : Prop where
  prior : neutral m c
  final : neutral parent child
  movement : OwnerContract.Paid (available m c dir) (receiving m c dir) n
    (available parent child dir) (receiving parent child dir)
  totalCash : (word parent 83).toNat + (word child 45).toNat = (word m 83).toNat + (word c 45).toNat
  revision : (word parent 101).toNat = (word m 101).toNat + 1
  count : read parent.data 99 2 = read m.data 99 2
  generation : word child 129 = word c 129
  remainder : word child 149 = word c 149
  parentFrame : BankSpend.framed m parent
  childFrame : ∀ j k, (j+k ≤ 45 ∨ 53 ≤ j) → read child.data j k = read c.data j k

theorem effect (ok : OwnerContract.Moved r now o m c n dir ([o,parent,child],es)) :
    Effect m c parent child n dir := by
  obtain ⟨auth,clear,zero,l,t,seq,pay,rev,images⟩ := ok
  have ms := auth.1.2.2.2.1
  have ps := auth.2.2.2.2.2.1
  obtain ⟨_,tail⟩ := List.cons.inj (Prod.mk.inj images).1
  obtain ⟨first,second⟩ := List.cons.inj tail
  have left := Venue.Owner.cashReadback m (if dir then l else t) seq ms
  have mf : BankSpend.framed m parent := by rw [first];exact BankSpend.frame _ _ ms
  have cf : ∀ i k, (i+k ≤ 45 ∨ 53 ≤ i) → read child.data i k = read c.data i k := by
    rw [(List.cons.inj second).1]
    exact disjoint64 _ _ _ (by omega)
  have pc : word parent 83 = (if dir then l else t) := by rw [first];exact left.1
  have cc : word child 45 = (if dir then t else l) := by
    rw [(List.cons.inj second).1]
    simp [word,read_write64 _ _ _ (by omega : 45 + 8 ≤ c.data.length)]
  have empty : OwnerContract.Flat child := by
    rw [OwnerContract.Flat,cf _ _ (by decide),cf _ _ (by decide)]
    exact zero
  refine ⟨risk clear zero,risk (BankSpend.staysClear mf clear) empty,?_,?_,?_,
    mf _ _ (by decide) (by decide),?_,?_,mf,cf⟩
  · unfold available receiving
    rw [pc,cc]
    cases dir <;> exact pay
  · rw [pc,cc]
    cases dir <;> simp only [OwnerContract.Paid,Bool.false_eq_true,ite_true,ite_false] at pay ⊢ <;> omega
  · have seqEq : word parent 101 = seq := by rw [first];exact left.2.1
    rw [seqEq,rev]
  · rw [word,word,cf 129 8 (by decide)]
  · rw [word,word,cf 149 8 (by decide)]

end Program.BankMoveEffect
