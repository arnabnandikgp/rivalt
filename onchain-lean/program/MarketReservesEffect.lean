import MarketReservesService

namespace Program.MarketReservesEffect
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesRule (parents allowed)
open MarketReservesPlan (Found)
open MarketReservesWire (resolve run)
open MarketReservesService (Ready)
open MarketReservesFunds (Trace Paid Permitted beginVault)
open MarketReservesStage (opened)
open MarketReservesAuthority (authority)
open MarketReservesFinish (finish write Saved)
open GovernInput (Frame)
variable {n a : Ptr} {i f : SvmState} {vb ib fb pb : UInt8}

structure Effect (s w : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) (k : Bumps) : Prop where
  steps : ∃ v i f t u, Trace s v i f t q (resolve s q) k.vault k.ins k.fees k.pool ∧
    Paid s v i f t q rt b ∧ Frame t u 408 ∧ Saved u w q b k

theorem body :
    run q n a s = .ok () w ↔
      ∃ k : Bumps, ∃ v i f t u z, Trace s v i f t q a k.vault k.ins k.fees k.pool ∧
        MarketReservesParents.run q t = .ok () u ∧ authority q a u = .ok k.auth z ∧
        finish q n k z = .ok () w := by
  change (do
    let vb ← beginVault q a
    let ib ← opened q .insurance
    let fb ← opened q .fees
    let pb ← opened q .pool
    MarketReservesParents.run q
    let ab ← authority q a
    finish q n ⟨vb,ib,fb,pb,ab⟩ : SolanaM Unit) s = _ ↔ _
  simp only [bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨vb,v,o1,ib,i,o2,fb,f,o3,pb,t,o4,u,o5,ab,z,o6,o7⟩
    exact ⟨⟨vb,ib,fb,pb,ab⟩,v,i,f,t,u,z,⟨o1,o2,o3,o4⟩,o5,o6,o7⟩
  · rintro ⟨⟨vb,ib,fb,pb,ab⟩,v,i,f,t,u,z,⟨o1,o2,o3,o4⟩,o5,o6,o7⟩
    exact ⟨vb,v,o1,ib,i,o2,fb,f,o3,pb,t,o4,u,o5,ab,z,o6,o7⟩

variable (h : Ready s q rt b)
include h

theorem conditions :
    (Permitted s q rt b k.vault k.ins k.fees k.pool ∧
      rt.find (MarketReservesRule.authSeeds b) = some (b.auth.raw.account.key,k.auth)) ↔
    allowed rt b ∧ Found rt b k := by
  rw [Permitted,MarketReservesService.balance h]
  unfold allowed Found
  exact ⟨fun ⟨⟨v,i,f,p,ok⟩,a⟩ => ⟨ok,v,i,f,p,a⟩,fun ⟨ok,v,i,f,p,a⟩ => ⟨⟨v,i,f,p,ok⟩,a⟩⟩

theorem applied (op : run q n (resolve s q) s = .ok () w) :
    n = 12 ∧ ∃ k, allowed rt b ∧ parents rt b ∧ Found rt b k ∧ Effect s w q rt b k := by
  obtain ⟨k,v,i,f,t,u,z,trace,par,auth,last⟩ := body.mp op
  obtain ⟨size,save⟩ := MarketReservesFinish.gate.mp last
  obtain ⟨allow,paid⟩ := MarketReservesFunds.applied h.contract.bank (MarketReservesService.payer h) trace
  obtain ⟨spec,response⟩ := MarketReservesService.prepared h trace paid
  obtain ⟨hit,fa⟩ := MarketReservesAuthority.applied (response _ par) auth
  obtain ⟨budget,found⟩ := (conditions h (k:=k)).mp ⟨allow,hit⟩
  have frame : Frame t z 408 := GovernInput.compose (spec.frame _ par) fa
  obtain ⟨post,store,result⟩ := MarketReservesService.ready h paid frame k
  rw [save] at store
  cases store
  exact ⟨size,k,budget,spec.iff.mp ⟨u,par⟩,found,⟨v,i,f,t,z,trace,paid,frame,result⟩⟩

theorem possible (budget : allowed rt b) (parents : parents rt b) (found : Found rt b k) :
    GovernProof.Success (run q 12 (resolve s q) s) := by
  obtain ⟨allow,hit⟩ := (conditions h).mpr ⟨budget,found⟩
  obtain ⟨v,i,f,t,trace⟩ := MarketReservesFunds.possible h.contract.bank (MarketReservesService.payer h) allow
  have paid := (MarketReservesFunds.applied h.contract.bank (MarketReservesService.payer h) trace).2
  obtain ⟨spec,response⟩ := MarketReservesService.prepared h trace paid
  obtain ⟨u,par⟩ := spec.iff.mpr parents
  obtain ⟨z,auth⟩ := MarketReservesAuthority.possible (response _ par) hit
  have fa := (MarketReservesAuthority.applied (response _ par) auth).2
  have frame : Frame t z 408 := GovernInput.compose (spec.frame _ par) fa
  obtain ⟨w,save,_⟩ := MarketReservesService.ready h paid frame k
  exact ⟨w,body.mpr ⟨k,v,i,f,t,u,z,trace,par,auth,MarketReservesFinish.gate.mpr ⟨rfl,save⟩⟩⟩

end Program.MarketReservesEffect
