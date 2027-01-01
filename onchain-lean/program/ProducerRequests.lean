import ProducerPlan

namespace Program.ProducerRequests
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open ProducerSeeds
open ProducerStage (Asked Tried)
open CreateBank (Allocated cost funds)
open ProducerRegistration (marginSeeds registrationSeeds)
open FirmEnrollOpen (runtime)
variable {s t u v : SvmState} {o m r y pid msg : Ptr}
    {owner cap reg sys : Raw} {env : Governance.Env} {addr : List Bytes → Option Key}
    {mf rf : UInt64} {mb rb : UInt8} {ix : Bytes}
open ProducerRegistration (firstCall bothCalls attempts allocated marginData registrationData funded domain selector)
open ProducerRent (Request)
variable {gov cfg dom prod code : Raw} {g c a p z j : Nat} {extra : List Raw} {other : List Nat}

open ProducerPlan
open ProducerRent (Open)

def Calls (s : SvmState) (o m r y pid msg : Ptr) (cap reg : Raw) (ordered : List (Nat × Nat)) :=
  let one := Tried s (CreateMargin.args s o msg) o m y pid 3 1698 cap
  let two := ∃ mb t, ProducerEnroll.newMargin o m y pid msg s = .ok mb t ∧
    Tried t (regArgs t msg) o r y pid 2 215 reg
  (ordered = [] ∧ ¬ one ∧ ¬ two) ∨ (ordered = [(4,1698)] ∧ one ∧ ¬ two) ∨
    (ordered = [(4,1698),(5,215)] ∧ one ∧ two)

variable (h : ProducerRent.Context s o m r y pid msg env owner cap reg sys mf rf ix)
  (front : Front (runtime s env addr).env gov owner cfg dom ix)
include h front

theorem calls :
    Calls s o m r y pid msg cap reg (attempts (runtime s env addr) ix (rows gov owner cfg dom cap reg prod code sys extra)
      (money g (funds s o) c a mf rf p z j other)) := by
  have both : (bothCalls (runtime s env addr) ix (rows gov owner cfg dom cap reg prod code sys extra)
      (money g (funds s o) c a mf rf p z j other)).isSome ↔
      ∃ k t, ProducerEnroll.newMargin o m y pid msg s = .ok k t ∧
        Tried t (regArgs t msg) o r y pid 2 215 reg := by
    simp only [Option.isSome_iff_exists,Prod.exists,two,front,true_and,ProducerRent.triedBoth h]
  have initial : (firstCall (runtime s env addr) ix (rows gov owner cfg dom cap reg prod code sys extra)
      (money g (funds s o) c a mf rf p z j other)).isSome ↔
      Tried s (CreateMargin.args s o msg) o m y pid 3 1698 cap := by
    simp only [Option.isSome_iff_exists,one,front,true_and,ProducerStage.reached h.initial]
  unfold attempts Calls
  dsimp only
  split
  · rename_i yes
    obtain ⟨k,t,a,b⟩ := both.mp yes
    have reach := (ProducerStage.reached h.initial).mpr ⟨k,(ProducerRent.charge h a).1.1⟩
    exact Or.inr (Or.inr ⟨rfl,reach,k,t,a,b⟩)
  · rename_i no
    split
    · next yes => exact Or.inr (Or.inl ⟨rfl,initial.mp yes,mt both.mpr no⟩)
    · next none => exact Or.inl ⟨rfl,mt initial.mpr none,mt both.mpr no⟩

theorem both :
    (∃ t, Open s t o m r y pid msg mb rb) ↔
      bothCalls (runtime s env addr) ix (rows gov owner cfg dom cap reg prod code sys extra)
        (money g (funds s o) c a mf rf p z j other) = some (mb,rb) ∧
      ProducerRegistration.cost (runtime s env addr) ≤ funds s o := by
  rw [ProducerRent.openBoth h,two,ProducerRegistration.cost,ProducerRent.price s env addr 1698,
    ProducerRent.price s env addr 215]
  exact ⟨fun a => ⟨⟨front,a.1⟩,a.2⟩,fun b => ⟨b.1.2,b.2⟩⟩

end Program.ProducerRequests
