import BankGrantRead

namespace Program.BankGrantIssue
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
open CreateGrant (payer cfg domainPtr marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open BankGrantStart BankGrantMap BankSetupLedger
open OwnerClock

open BankGrantRead
variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh

theorem parsed (post : SvmState) :
    CreateWire.entry p s = .ok () post ↔
      ∃ t u b w, Auth s t u p xs len ∧ opened t u w p xs len b ∧
        CreateGrant.complete (domainPtr p xs) (marketPtr p xs) (dst p xs)
          (OwnerPair.message p xs) b w = .ok () post := by
  rw [route h.bank.wire h.bank.selector sh.fits]
  simp only [body,bind_ok_iff,OwnerContext.one]
  constructor
  · rintro ⟨t,auth,ok⟩
    obtain ⟨u,b,w,check,op,last⟩ := (CreateGrant.run (pid := OwnerPair.program p xs len)
      (pre h sh auth) _ _ _ post).mp ok
    exact ⟨t,u,b,w,⟨auth,check⟩,op,last⟩
  · rintro ⟨t,u,b,w,⟨auth,check⟩,op,last⟩
    exact ⟨t,auth,(CreateGrant.run (pre h sh auth) _ _ _ post).mpr ⟨u,b,w,check,op,last⟩⟩

theorem admitted (b : UInt8) :
    (∃ t u w, Auth s t u p xs len ∧ opened t u w p xs len b) ↔
    GovernContract.Root e (row s p xs 0) (row s p xs 1) (row s p xs 2) ∧
    Governance.market e (row s p xs 2) (row s p xs 3) ∧
    CreateSingle.Permitted s (payer p xs) 88 e (row s p xs 0) (row s p xs 4)
      (row s p xs 5) (seeds s p xs len) b := by
  have proto := GovernRoot.authority (link h sh)
  have check (t : SvmState) (one : root p xs len s = .ok () t) :=
    (CreateGrant.marketCheck (d := row s p xs 2) (dom := domainPtr p xs) (market h sh one)
      (keyAfter (link h sh).domainImage.info.address (proto.frame t one))).iff
  constructor
  · rintro ⟨t,u,w,auth,op⟩
    have alloc := (CreateSingle.allocation (mapping h sh auth) op).1
    obtain ⟨bal,rent⟩ := same h sh auth.1
    unfold CreateSingle.Permitted at alloc
    rw [bal,rent] at alloc
    exact ⟨proto.iff.mp ⟨_,auth.1⟩,(check t auth.1).mp ⟨_,auth.2⟩,alloc⟩
  · rintro ⟨r,l,ready,addr,paid⟩
    obtain ⟨t,one⟩ := proto.iff.mpr r
    obtain ⟨u,two⟩ := (check t one).mpr l
    have auth : Auth s t u p xs len := ⟨one,two⟩
    obtain ⟨bal,rent⟩ := same h sh one
    rw [← bal,← rent] at paid
    obtain ⟨w,op⟩ := (CreateSingle.admissible (mapping h sh auth) (b := b)).mpr ⟨ready,addr,paid⟩
    exact ⟨t,u,w,auth,op⟩

theorem finished (auth : Auth s t u p xs len) (op : opened t u w p xs len b) :
    let bs := args s p xs len
    let valid := CreateGrantClock.eligible (role bs) (holder bs) (expiry bs) e.clock.time
    let action := CreateGrant.complete (domainPtr p xs) (marketPtr p xs) (dst p xs)
      (OwnerPair.message p xs) b w
    (¬ valid → action = .err 6001 (stamp w)) ∧
    (valid → ∃ post, action = .ok () post ∧
      StoreImage.Updated (stamp w) post (AccountView.dataPtr (dst p xs))
        (CreateGrantStore.record (row s p xs 2).account.key (holder bs)
          (field (row s p xs 3) 42 4) (role bs) b (expiry bs))) := by
  have alloc := (CreateSingle.allocation (mapping h sh auth) op).2
  have keep := readback h sh auth op
  obtain ⟨fr,step⟩ := CreateGrantClock.step keep.input
  simp only [CreateGrant.complete,Bind.bind,SolanaM.bind,step]
  constructor
  · intro bad
    rw [ite_eq_right bad]
  · intro good
    rw [ite_eq_left good]
    exact CreateGrantStore.written (OwnerScratch.keepInput alloc.zero keep.dstAbove fr)
      (OwnerScratch.keepInput keep.domain keep.domAbove fr)
      (OwnerScratch.keepInput keep.input.holder keep.input.above fr)
      (OwnerScratch.keepInput keep.market keep.idAbove fr)
      (by simp [field,(market h sh auth.1).size])
      keep.dx keep.dy keep.dm _ b _

end Program.BankGrantIssue
