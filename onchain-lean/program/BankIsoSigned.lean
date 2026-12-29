import BankIsoDecision

namespace Program.BankIsoSigned
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateIso (payer marginPtr marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open BankIsoStart BankSetupLedger
open BankIsoShape BankIsoRead
open BankIsoDecision BankCreationFailure

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : SvmStep Unit → Prop
  | .ok _ post => Request s p xs len e keys ∧ Output s post p xs len e
  | .err code post =>
    ¬ Request s p xs len e keys ∧ Failure s p xs len .isolated code post ∧
    OwnerReceipt.visible s (.err code post) = s

theorem refused (h : Context s p xs len e keys) :
    (¬ Request s p xs len e keys) ↔
    ∃ code post, CreateWire.entry p s = .err code post ∧
      Failure s p xs len .isolated code post ∧ OwnerReceipt.visible s (CreateWire.entry p s) = s :=
  BankCreationFailure.refused h.bank.wire h.bank.selector (decision h)

theorem complete (h : Context s p xs len e keys) :
    Receipt s p xs len e keys (CreateWire.entry p s) := by
  cases result : CreateWire.entry p s with
  | ok r post =>
    cases r
    exact commit h result
  | err code v =>
    have bad := failed h.bank.wire h.bank.selector result
    exact ⟨(refused h).mpr ⟨code,v,result,bad,by rw [result];rfl⟩,bad,rfl⟩

theorem settled (input : Engine.Inputs) (h : Context s p xs len input.env keys)
    (profile : Profile (CreateRent.schedule s.rent) input.env (row s p xs 0) (cash xs 0))
    (price : CreateRent.Supported s.rent 157)
    (ok : CreateWire.entry p s = .ok () t) :
    BankCreationRent.Projected s t p xs len input .isolated 3 157 := by
  obtain ⟨⟨sh,_,paid,par,out,dispatch⟩,call,_,_,_,empty,key,prog,debit,credit,_⟩ := commit h ok
  have cnt : xs.length = 5 := sh.start.fits.1
  have ready := ((CreateIso.host ..).mp dispatch).1
  have stable : BankSingleRent.Stable [row s p xs 1,row s p xs 2]
      [BankIsoImage.updated s t p xs,row s p xs 2] [cash xs 1,cash xs 2] :=
    .cons rfl rfl (.cons rfl rfl .nil)
  exact BankCreationRent.settled input h.bank.selector (table h sh) h.bank.canonical
    (by omega : 3 < xs.length) (by decide) (congrArg UInt64.toNat sh.start.fresh.2)
    rfl (by decide) (BankSignDecision.rows s p cnt) (by rw [cnt];rfl) rfl stable
    profile price ready paid debit credit empty key prog call

/-- Both counters are tested after allocation. With a full child count the
revision is never consulted. With a full revision the tentative child count
is visible in the error state only. -/
theorem exhausted (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
    (perm : CreateSingle.Permitted s (payer p xs) 157 e (row s p xs 0)
      (row s p xs 3) (row s p xs 4)
      (CreateIso.seeds (row s p xs 1) (row s p xs 2) (sub s p xs len)) b)
    (valid : CreateIsoGuard.Valid e (row s p xs 0) (row s p xs 1) (row s p xs 2))
    (full : ¬ Wire.read (row s p xs 1).data 99 2 + 1 < 65536 ∨
      Transfer.next (CashWire.word (row s p xs 1) 101) = none) :
    ∃ w t, opened s w p xs len b ∧ Frame w t 192 ∧
      CreateWire.entry p s =
        (if Wire.read (row s p xs 1).data 99 2 + 1 < 65536 then
          .err 6010 (CreateIsoParent.counted t (AccountView.dataPtr (marginPtr p xs)))
        else .err 6011 t) ∧ OwnerReceipt.visible s (CreateWire.entry p s) = s := by
  obtain ⟨w,op⟩ := (CreateSingle.admissible (mapping h sh.start)).mpr perm
  have input := view h sh op
  have check := CreateIsoGuard.checked input (CreateIsoEntry.signed perm.1.1)
  obtain ⟨t,auth⟩ := check.iff.mpr valid
  have f := check.frame t auth
  have a := input.parent.view
  have im := OwnerScratch.keepInput a.margin a.aboveM (below f)
  have next := CreateIsoParent.result im a.size
  refine ⟨w,t,op,f,?_⟩
  obtain ⟨first,v,found,paid⟩ := op
  have setup : CreateIso.setup (marginPtr p xs) (marketPtr p xs) (dst p xs)
      (OwnerPair.program p xs len) (OwnerPair.message p xs) s =
      .ok (CreateIso.buf s,b) v := by
    rw [CreateIso.setupStep,bind_ok_iff]
    exact ⟨_,_,found,rfl⟩
  rw [route h.bank.wire h.bank.selector sh.start.fits]
  by_cases room : Wire.read (row s p xs 1).data 99 2 + 1 < 65536
  · rw [ite_eq_left room,full.resolve_left (fun bad => bad room)] at next
    simp only [body,CreateIso.parts,Bind.bind,SolanaM.bind,first,setup,paid,
      CreateIso.complete,auth,next,ite_eq_left room]
    exact ⟨trivial,rfl⟩
  · rw [ite_eq_right room] at next
    simp only [body,CreateIso.parts,Bind.bind,SolanaM.bind,first,setup,paid,
      CreateIso.complete,auth,next,ite_eq_right room]
    exact ⟨trivial,rfl⟩

end Program.BankIsoSigned
