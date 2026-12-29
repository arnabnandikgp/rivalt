import BankRiskLayoutRead

namespace Program.BankRiskLayoutIssue
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateLayout (payer cfg marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open BankRiskLayoutStart BankSetupLedger BankRiskLayoutRead
open CreateLayoutGuard

variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh

theorem parsed (post : SvmState) :
    CreateWire.entry p s = .ok () post ↔
      ∃ u b w, Auth s u p xs len ∧ opened s u w p xs len b ∧
        CreateLayout.complete (marketPtr p xs) (dst p xs) (OwnerPair.message p xs) b w =
          .ok () post := by
  rw [route h.bank.wire h.bank.selector sh.fits]
  simp only [body,CreateLayout.parts,bind_ok_iff,OwnerContext.one,CreateLayout.setupStep,
    pure_ok_iff,opened,CreateSingle.Opened,CreateFresh.fresh (pre h sh)]
  constructor
  · rintro ⟨_,⟨ready,rfl⟩,t,key,u,check,_,v,⟨b,z,ok,rfl,rfl⟩,w,call,last⟩
    exact ⟨u,b,w,⟨t,key,check⟩,⟨⟨ready,trivial⟩,_,ok,call⟩,last⟩
  · rintro ⟨u,b,w,⟨t,key,check⟩,⟨⟨ready,_⟩,v,ok,call⟩,last⟩
    exact ⟨_,⟨ready,rfl⟩,t,key,u,check,_,_,⟨b,v,ok,rfl,rfl⟩,w,call,last⟩

theorem admitted (b : UInt8) :
    (∃ u w, Auth s u p xs len ∧ opened s u w p xs len b) ↔
    Root e (row s p xs 0) (row s p xs 1) ∧ Listed e (row s p xs 2) ∧
    CreateSingle.Permitted s (payer p xs) 64 e (row s p xs 0) (row s p xs 3)
      (row s p xs 4) (CreateLayout.seeds (row s p xs 2)) b := by
  have proto := (protocol (link h sh)).iff
  constructor
  · rintro ⟨u,w,auth,op⟩
    have alloc := (CreateSingle.allocation (mapping h sh auth) op).1
    obtain ⟨t,one,two⟩ := auth
    exact ⟨proto.mp ⟨_,one⟩,(CreateLayoutGuard.listed (market h sh one)).iff.mp ⟨_,two⟩,alloc⟩
  · rintro ⟨r,l,perm⟩
    obtain ⟨t,one⟩ := proto.mpr r
    obtain ⟨u,two⟩ := (CreateLayoutGuard.listed (market h sh one)).iff.mpr l
    have auth : Auth s u p xs len := ⟨t,one,two⟩
    obtain ⟨w,op⟩ := (CreateSingle.admissible (mapping h sh auth)).mpr perm
    exact ⟨u,w,auth,op⟩

theorem finished (auth : Auth s u p xs len) (op : opened s u w p xs len b) :
    let bs := args s p xs len
    let valid := CreateLayoutStore.limits (tick bs) (shards bs) (cap bs)
    let action := CreateLayout.complete (marketPtr p xs) (dst p xs) (OwnerPair.message p xs) b w
    (¬ valid → action = .err 6021 w) ∧
    (valid → ∃ post, action = .ok () post ∧
      StoreImage.Updated w post (AccountView.dataPtr (dst p xs))
        (CreateLayoutStore.record (field (row s p xs 2) 10 36)
          (CreateLayoutStore.terms (tick bs) (shards bs) (cap bs)) b)) := by
  have alloc := (CreateSingle.allocation (mapping h sh auth) op).2
  have keep := readback h sh auth op
  have sz : (row s p xs 2).data.length = 83 := BankTable.size.trans sh.market.width
  simp only [CreateLayout.complete,Bind.bind,SolanaM.bind,CreateLayoutStore.step keep.input]
  constructor
  · intro bad
    rw [ite_eq_right bad]
  · intro good
    rw [ite_eq_left good]
    exact CreateLayoutStore.written alloc.zero keep.payload keep.input (by simp [field,sz])
      (CreateLayoutStore.size ..) keep.left keep.right b

end Program.BankRiskLayoutIssue
