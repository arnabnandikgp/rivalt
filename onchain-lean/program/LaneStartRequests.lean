import LaneStartPlan

namespace Program.LaneStartRequests
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneStartSeeds
open ProducerStage (Asked Tried)
open CreateBank (Allocated cost funds)
open LaneStartWire (positionSeeds laneSeeds)
open FirmEnrollOpen (runtime)
variable {s t u v : SvmState} {o m r y pid ma rg market : Ptr}
    {owner pos lane sys : Raw} {env : Governance.Env} {addr : List Bytes → Option Key}
    {mf rf : UInt64} {mb rb : UInt8} {root listed ident : Raw}

open LaneStartWire (headers selector)
open LaneStartRent (Request)
variable {gov cfg budget prod code book price : Raw} {g c a f i j p z b l n : Nat}
    {extra : List Raw} {other : List Nat} {ix : Bytes}


open LaneStartPlan
open LaneStartRent (Open)
variable (distinct : LaneStartHost.early (rows gov owner cfg ident root listed budget pos lane prod code book price sys extra) = true)
def Calls (s : SvmState) (o m r y pid ma rg market : Ptr) (pos lane : Raw) (ordered : List (Nat × Nat)) :=
  let one := Tried s (posArgs s ma market) o m y pid 4 157 pos
  let two := ∃ mb t, LaneStartAccess.newPosition o m y pid ma market s = .ok mb t ∧
    Tried t (laneArgs t rg market) o r y pid 4 191 lane
  (ordered = [] ∧ ¬ one ∧ ¬ two) ∨ (ordered = [(7,157)] ∧ one ∧ ¬ two) ∨
    (ordered = [(7,157),(8,191)] ∧ one ∧ two)

variable (h : LaneStartRent.Context s o m r y pid ma rg market env owner pos lane sys mf rf root listed ident)
  (front : Front (runtime s env addr).env gov owner cfg ident root listed budget sys ix)
include h front distinct

theorem calls :
    Calls s o m r y pid ma rg market pos lane (LaneStartHost.calls (runtime s env addr) ix (rows gov owner cfg ident root listed budget pos lane prod code book price sys extra)
      (money g (funds s o) c a f i j mf rf p z b l n other)) := by
  have both : (LaneStartHost.both (runtime s env addr) ix (rows gov owner cfg ident root listed budget pos lane prod code book price sys extra)
      (money g (funds s o) c a f i j mf rf p z b l n other)).isSome ↔
      ∃ k t, LaneStartAccess.newPosition o m y pid ma market s = .ok k t ∧
        Tried t (laneArgs t rg market) o r y pid 4 191 lane := by
    simp only [Option.isSome_iff_exists,Prod.exists,two distinct,front,true_and,LaneStartRent.triedBoth h]
  have initial : (LaneStartHost.first (runtime s env addr) ix (rows gov owner cfg ident root listed budget pos lane prod code book price sys extra)
      (money g (funds s o) c a f i j mf rf p z b l n other)).isSome ↔
      Tried s (posArgs s ma market) o m y pid 4 157 pos := by
    simp only [Option.isSome_iff_exists,one distinct,front,true_and,ProducerStage.reached h.initial]
  unfold LaneStartHost.calls Calls
  dsimp only
  split
  · rename_i yes
    obtain ⟨k,t,a,b⟩ := both.mp yes
    have reach := (ProducerStage.reached h.initial).mpr ⟨k,(LaneStartRent.charge h a).1.1⟩
    exact Or.inr (Or.inr ⟨rfl,reach,k,t,a,b⟩)
  · rename_i no
    split
    · next yes => exact Or.inr (Or.inl ⟨rfl,initial.mp yes,mt both.mpr no⟩)
    · next none => exact Or.inl ⟨rfl,mt initial.mpr none,mt both.mpr no⟩

theorem both :
    (∃ t, Open s t o m r y pid ma rg market mb rb) ↔
      LaneStartHost.both (runtime s env addr) ix (rows gov owner cfg ident root listed budget pos lane prod code book price sys extra)
        (money g (funds s o) c a f i j mf rf p z b l n other) = some (mb,rb) ∧
      LaneStartHost.cost (runtime s env addr) ≤ funds s o := by
  rw [LaneStartRent.openBoth h,two distinct,LaneStartHost.cost,ProducerRent.price s env addr 157,
    ProducerRent.price s env addr 191]
  exact ⟨fun a => ⟨⟨front,a.1⟩,a.2⟩,fun b => ⟨b.1.2,b.2⟩⟩

end Program.LaneStartRequests
