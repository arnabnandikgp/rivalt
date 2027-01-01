import CohortCloseDecision

namespace Program.CohortCloseConsent
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open Governance (field asBytes)
open SweepFeesRule (environment withData)
open MarketReservesRule (typed)
open AdlPermitRule (linked pda current address)
open ReceiptFinalHistorical (atoms amount scale cap)
open FlatDefaultRule (advances advance)
open CohortCloseCreateRule (Permit receiptSeeds progressSeeds)
open CohortCloseRule
variable {rt : Runtime} {b : Bundle} {msg : Bytes} {slot : Ptr} {rows : List Row}
open Venue.Tick (Member Cell Location)
open Rivalt.Risk (Leg claim)
open Portfolio (quantum)
open Cross (enc)
open CohortClosePlan

open CohortCloseDecision
open CohortCloseSettlement
open CohortCloseLane
variable {tail post out : List Row} {ev : List Bytes} {p : Plan} {gen : Nat}

structure Ready (rt : Runtime) (slot : Ptr) (msg : Bytes) (b : Bundle) (tail : List Row) (p : Plan) : Prop where
  initial : initialState rt msg b
  creation : Permit rt msg b.posts p.rb p.gb
  checked : afterRent rt slot msg b tail
  source : found rt b tail (Wire.read msg 40 2) (origin msg) = some (p.source,p.cell)
  valid : admitted rt msg b slot p
  known : referenced rt b p tail = true

structure Commit (rt : Runtime) (slot : Ptr) (msg : Bytes) (b : Bundle) (tail : List Row)
    (p : Plan) (post : List Row) (gen : Nat) : Prop where
  ready : Ready rt slot msg b tail p
  space : room b p.cell (quote b msg p.cell)
  moved : migration rt b msg tail p.source p.cell = some (post,gen)
  bump : counters b p.cell

theorem shape (op : CohortCloseRule.parse rows = some (b,tail)) : rows = b.list tail := by
  unfold CohortCloseRule.parse at op
  split at op
  · cases op;rfl
  · contradiction

theorem parsed : CohortCloseRule.parse (b.list tail) = some (b,tail) := rfl

theorem guarded (h : Prop) [Decidable h] (u : Unit) :
    (guard h : Option Unit) = some u ↔ h := by
  cases u
  by_cases yes : h
  · exact iff_of_true (by simp [guard,yes]) yes
  · exact iff_of_false (by simp only [guard,yes,ite_false]; exact nofun) yes

theorem independent (h : Prop) : (∃ _ : Unit, h) ↔ h :=
  ⟨fun ⟨_,ok⟩ => ok,fun ok => ⟨(),ok⟩⟩

theorem offeredIff : offered rt slot msg b tail = some p ↔ Ready rt slot msg b tail p := by
  simp only [offered,guarded,Bind.bind,Option.bind_eq_some_iff,Prod.exists,independent,pure,Option.some.injEq]
  constructor
  · rintro ⟨i,rk,rb,_,gk,gb,_,permit,ch,src,c,eq,⟨a,k⟩,rfl⟩
    exact ⟨i,permit,ch,eq,a,k⟩
  · rintro ⟨i,permit,ch,eq,a,k⟩
    exact ⟨i,_,_,permit.1,_,_,permit.2.1,permit,ch,_,_,eq,⟨a,k⟩,rfl⟩

theorem accepted : attempt rt slot msg (b.list tail) = some (out,ev) ↔
    ∃ p post gen, Commit rt slot msg b tail p post gen ∧
      out = (result rt slot msg b p gen).list post ∧ ev = events b msg p gen := by
  simp only [attempt,parsed,finish,Bind.bind,Option.bind_eq_some_iff,Prod.exists,
    Option.some.injEq,Prod.mk.injEq,exists_eq_left',offeredIff,guarded,independent,pure]
  constructor
  · rintro ⟨p,r,h,post,gen,m,c,rfl,rfl⟩
    exact ⟨p,post,gen,⟨r,h,m,c⟩,rfl,rfl⟩
  · rintro ⟨p,post,gen,⟨r,h,m,c⟩,rfl,rfl⟩
    exact ⟨p,r,h,post,gen,m,c,rfl,rfl⟩

theorem projected (h : attempt rt slot msg rows = some (out,ev)) :
    ∃ b tail p post gen, rows = Bundle.list b tail ∧ Commit rt slot msg b tail p post gen ∧
      out = (result rt slot msg b p gen).list post ∧ ev = events b msg p gen := by
  cases dec : CohortCloseRule.parse rows with
  | none => simp [attempt,dec] at h
  | some pair =>
    obtain ⟨b,tail⟩ := pair
    obtain rfl := shape dec
    obtain ⟨p,post,gen,c,yes⟩ := accepted.mp h
    exact ⟨b,tail,p,post,gen,rfl,c,yes⟩

end Program.CohortCloseConsent
