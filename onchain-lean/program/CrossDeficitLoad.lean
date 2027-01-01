import CrossDeficitReview

namespace Program.CrossDeficitLoad
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CollectSequence (bind refused)
open CrossDeficitRead (pos)
open CrossDeficitPortfolio (snapshot visit)
open CrossDeficitSnapshot (locate authenticate pass Found)
open CrossDeficitBalance (Balance)
open PlacementPreview (sound)
open BankTrace (Silent)
variable {s t u : SvmState} {ctx ma addr : Ptr} {i : Nat}

open CrossDeficitDiscover (directory permitted row)
open CrossDeficitReview (Fields Reviewed compare)

theorem result (h : Fields s ctx ma rt slot b rest i xs) :
    match load rt slot b rest i with
    | none => ∃ code t, visit ctx ma (UInt64.ofNat i) s = .err code t ∧ traceOf t = traceOf s
    | some x => ∃ t, visit ctx ma (UInt64.ofNat i) s = .ok () t ∧ Reviewed s t ctx ma b i xs x := by
  have service := h.service
  rw [CrossDeficitReview.parts h]
  cases found : directory rt b rest i with
  | none =>
    rw [found] at service
    obtain ⟨code,t,fail,quiet⟩ := service
    rw [CrossDeficitDiscover.model,found,CrossDeficitSnapshot.parts,GovernRole.assoc]
    exact ⟨code,t,refused fail _,quiet⟩
  | some c =>
    rw [found] at service
    obtain ⟨f,t,read⟩ := service
    have auth (addr : Ptr) (u : SvmState) :=
      CrossDeficitSnapshot.accepted (q:=addr) (u:=u) read.fetch read.rows read.space read.pid
    by_cases yes : permitted rt slot b i c
    · have snap := (auth (dataPtr f.risk) t).mpr ⟨yes,rfl,rfl⟩
      rw [bind snap]
      by_cases valid : Portfolio.validLeg (RiskWire.readLeg b.ma.raw i) = true
      · have loaded : load rt slot b rest i = some (row b i c) := by
          rw [CrossDeficitDiscover.model,found,Option.bind_some,ite_eq_left ⟨yes,valid⟩]
        have current := CrossDeficitEligibility.loaded loaded
        have image : CrossDeficitRead.Images t (ctx+160) ma (dataPtr f.risk) b (row b i c) i :=
          ⟨read.rows.margin,read.rows.quote.data,read.room,read.low,read.high⟩
        obtain ⟨v,w,k,flag,cap,fr,added,op,balance⟩ :=
          CrossDeficitBalance.next image current read.frame read.floor read.prior h.known
            (by rw [h.count];exact h.small)
        obtain ⟨state,order,last⟩ := CrossDeficitReview.compared ctx (pos ma i) (UInt64.ofNat i) w
        rw [loaded,bind op]
        exact ⟨state,order,⟨t,v,w,k,cap,fr,added,balance,order⟩,
          last.trans (added.quiet.trans (fr.trace.trans read.quiet))⟩
      · have lo : t.stackSp.toNat ≤ ma.toNat := by have := read.low;have := read.frame;omega
        obtain ⟨v,fail,quiet⟩ := CrossDeficitDiscover.badPosition (b:=b) (i:=i)
          read.rows.margin (by have := read.room;omega) lo read.floor valid ctx (dataPtr f.risk)
        rw [CrossDeficitDiscover.model,found,Option.bind_some,ite_eq_right (fun h => valid h.2)]
        exact ⟨6010,v,refused fail _,quiet.trans read.quiet⟩
    · have quiet := CrossDeficitDiscover.quiet ctx (pos ma i) f t
      have op : snapshot ctx (pos ma i) s = authenticate ctx (pos ma i) f t := by
        rw [CrossDeficitSnapshot.parts,bind read.fetch]
      cases run : authenticate ctx (pos ma i) f t with
      | ok addr u => exact (yes ((auth _ _).mp (op.trans run)).1).elim
      | err code u =>
        rw [run] at quiet
        rw [CrossDeficitDiscover.model,found,Option.bind_some,ite_eq_right (fun h => yes h.1)]
        exact ⟨code,u,refused (op.trans run) _,(show traceOf u = traceOf t from quiet).trans read.quiet⟩

end Program.CrossDeficitLoad
