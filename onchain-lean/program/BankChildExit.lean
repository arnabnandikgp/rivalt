import BankWireTriple
import Venue.Release

namespace Program.BankChildExit
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Rivalt.Risk
variable {m c parent child o : Raw} {r : Runtime}

/- A flat slot has no claim at any later mark or funding index. The
trader-only precondition on funded fractions is deliberately separate. -/
def neutral (c : Raw) :=
  word c 45 = 0 ∧ read c.data 137 8 = 0 ∧ read c.data 145 4 = 0 ∧
  (Release.leg c).q = 0 ∧ ∀ price index rate,
    claim (Release.leg c) price index = 0 ∧ health (Release.leg c) 0 price index rate = 0

theorem flat (empty : word c 45 = 0) (zero : OwnerContract.Flat c) : neutral c := by
  obtain ⟨q,b,k,t,f,h,n⟩ := (OwnerFrame.position c).mp zero
  have leg : Release.leg c = ⟨0,0,0,0,0⟩ := by
    simp only [Release.leg,BankFlat.zero q,BankFlat.zero b,BankFlat.zero k,
      BankFlat.zero t,BankFlat.zero f]
  exact ⟨empty,h,n,by rw [leg],fun _ _ _ => by simp [leg,health,claim]⟩

structure Effect (m c parent child : Raw) : Prop where
  prior : neutral c
  final : neutral child
  cash : word parent 83 = word m 83
  portfolio : OwnerBook.exposure parent = OwnerBook.exposure m
  attributes : OwnerBook.child child = OwnerBook.child c
  generation : (word child 129).toNat = (word c 129).toNat+1
  revision : (word parent 101).toNat = (word m 101).toNat+1
  count : read parent.data 99 2 + 1 = read m.data 99 2
  remainder : word child 149 = word c 149
  retired : byte child 44 = 1 ∧ ∀ r o a, Venue.Owner.isolated r o a child = false
  childFrame : ∀ j n, (j+n ≤ 44 ∨ 45 ≤ j) → (j+n ≤ 129 ∨ 137 ≤ j) →
    read child.data j n = read c.data j n
  parentFrame : ∀ j n, (j+n ≤ 99 ∨ 109 ≤ j) → read parent.data j n = read m.data j n

theorem effect (ok : OwnerContract.Closed r o m c ([o,parent,child],[])) :
    Effect m c parent child := by
  obtain ⟨auth,cash,zero,pos,g,seq,gen,rev,images⟩ := ok
  have ms := auth.1.2.2.2.1
  have ps := auth.2.2.2.2.2.1
  obtain ⟨_,tail⟩ := List.cons.inj (Prod.mk.inj images).1
  obtain ⟨first,second⟩ := List.cons.inj tail
  have step := Venue.Owner.retirePosition.mpr
    ⟨cash,(OwnerContract.flat_iff _).mpr zero,pos,g,seq,gen,rev,first,(List.cons.inj second).1⟩
  obtain ⟨flag,_,_,generation,empty,fraction,dead,revision,count,paid,cf,mf⟩ :=
    OwnerFrame.closedChild ms ps step
  obtain ⟨portfolio,_,attrs,_⟩ := OwnerBook.childPreserved ms ps step
  refine ⟨flat cash zero,flat empty ?_,paid,portfolio,attrs,generation,revision,count,
    fraction,⟨flag,dead⟩,cf,mf⟩
  rw [OwnerContract.Flat,cf 57 72 (by decide) (by decide),cf 137 12 (by decide) (by decide)]
  exact zero

theorem directory {others : List Key} (h : Effect m c parent child)
    (registered : read m.data 99 2 = (c.account.key :: others).length)
    (unique : (c.account.key :: others).Nodup) (trader : word c 149 = 0) :
    read parent.data 99 2 = others.length ∧ c.account.key ∉ others ∧ others.Nodup ∧
    word child 149 = 0 := by
  have count := h.count
  rw [registered,List.length_cons] at count
  exact ⟨Nat.add_right_cancel count,(List.nodup_cons.mp unique).1,
    (List.nodup_cons.mp unique).2,h.remainder.trans trader⟩

end Program.BankChildExit
