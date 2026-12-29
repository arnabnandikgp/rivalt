import BankRegTrial

namespace Program.BankRegPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
open BankRegTree BankRegAuth GovernInput BankSetupSpace BankSetupRegion RegisterTree
variable {kind : Kind} {n : Ptr} {used : Nat} {b : UInt8} {w : SvmState}
open BankRegScratch BankRegRead
variable {keys : Nat → Key}
open BankRegBank BankSetupLedger
open CreateBank BankSetupMap
variable {post : SvmState} {i : Nat} {bs par : Bytes} {events : List Bytes}
open BankRegTrial
variable {code : Ptr} {x : Slots} {plan : Plan} {o d y : Raw} {seeds : List Bytes}

theorem openedNode (view : View s x plan e o d y seeds)
    (ok : node x plan s = .ok b w) :
    CreateFresh.Ready o d y 0 ∧
    ∃ t bump v, plan.check s = .ok () t ∧ Open t v x plan bump ∧ w = RegisterNode.header v x.dst bump := by
  simp only [node,bind_ok_iff,OwnerContext.one,pure_ok_iff,CreateFresh.fresh view.fresh] at ok
  obtain ⟨_,⟨ready,rfl⟩,t,yes,_,alloc,_,rfl⟩ := ok
  obtain ⟨b,u,op,eq⟩ := (RegisterNode.allocate (view.mapping t yes) _).mp alloc
  exact ⟨ready,t,b,u,yes,op,eq⟩

theorem openedPage (input : CreateFresh.Linked s x.g x.dst x.sys o d y 0)
    (ok : trial x .page s = .ok b w) :
    ∃ t, RegisterPageRoute.auth x s = .ok () t ∧ RegisterPageRoute.opened s t w x b := by
  simp only [trial,bind_ok_iff,OwnerContext.one,RegisterPageRoute.setupStep,
    pure_ok_iff,CreateFresh.fresh input] at ok
  obtain ⟨_,⟨ready,rfl⟩,t,yes,_,_,⟨_,v,find,rfl,rfl⟩,_,call,rfl,rfl⟩ := ok
  exact ⟨t,yes,(CreateFresh.fresh input).mpr ⟨ready,rfl⟩,_,find,call⟩

theorem initial (ok : trial (slots p xs len) kind s = .ok b w) :
    GovernProof.Success (BankRegFresh.check p xs (selector kind) s) := by
  cases kind <;> simp only [trial,node,bind_ok_iff,OwnerContext.one] at ok
  all_goals
    obtain ⟨v,start,_⟩ := ok
    exact ⟨v,start⟩

theorem required (h : BankObserved.Input s p xs len)
    (fits : Fits xs len (selector kind)) (ok : trial (slots p xs len) kind s = .ok b w) :
    Shape xs (receiver s p xs len) len kind := by
  obtain ⟨v,first⟩ := initial ok
  have roles := BankRegFresh.shape h fits first
  have link := BankRegFresh.linked h fits roles
  have ready := ((CreateFresh.fresh link).mp first).1
  have empty := ready.2.2.2.1
  rw [show BankRegAllocation.dest (selector kind) = 2 by cases kind <;> rfl] at empty link
  rw [show BankRegAllocation.system (selector kind) = 3 by cases kind <;> rfl] at link
  have count : xs.length = 4 := by rw [fits.1];cases kind <;> rfl
  refine ⟨fits,roles,empty,BankDescriptor.passed h (by omega) (BankObserved.initial s) ?_⟩
  cases kind <;> simp only [trial,node,root,RegisterChild.child,RegisterPageRoute.auth,slots,
    bind_ok_iff,OwnerContext.one,CreateFresh.fresh link,Register.layout,Register.directory] at ok
  all_goals
    obtain ⟨_,⟨_,rfl⟩,_,head,_⟩ := ok
    obtain ⟨_,start,_⟩ := head
    exact (BankObserved.header start).1

theorem scan (x d n : Ptr) (parent : Bool) (s : SvmState) :
    RegisterWire.extra x d n parent s = .err 2040 s ∨
    RegisterWire.extra x d n parent s = .err 6000 s := by
  rw [RegisterWire.extra]
  split
  · exact .inr rfl
  next h =>
    obtain ⟨y,step⟩ : ∃ y, AccountView.nextCursor x s = .ok y s := by
      simp only [AccountView.nextCursor,Bind.bind,SolanaM.bind,rawLoadU8]
      split <;> exact ⟨_,rfl⟩
    simp only [Bind.bind,SolanaM.bind,step,rawLoadU8,SolanaM.require]
    by_cases bad : (s.readU8 y == 0 || (s.readU8 y).toUInt64 == d || (parent && s.readU8 y == 1)) = true
    · simp only [bad,Bool.not_true, Bool.false_eq_true,ite_false]
      exact .inl rfl
    · have good := Bool.eq_false_iff.mpr bad
      simp only [good,Bool.not_false,ite_true]
      exact scan y d (n-1) parent s
termination_by n.toNat
decreasing_by
  have h : n ≠ 0 := by assumption
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  rw [UInt64.toNat_sub_of_le,show (1:Ptr).toNat = 1 by rfl]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by change 1 ≤ n.toNat;omega)

end Program.BankRegPrefix
