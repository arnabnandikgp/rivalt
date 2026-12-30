import BankDomainServices

namespace Program.BankDomainPlace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateDomainFlow (Slots Trace dom vault ledger total)
open CreateDomainRoute (root)
open CreateDomainLookup (buf domArgs authArgs vaultArgs cashArgs)
open CreateDomainHost
variable {v w z post : SvmState} {db ab vb lb b : UInt8} {n q pid : Ptr} {used k : Nat} {x : Slots}
open BankDomainStage
open BankDomainStart

structure Places (s : SvmState) (x : Slots) : Prop where
  payLow : s.stackSp.toNat ≤ (x.g+ABI.accLamportsOffset).toNat
  pay : (x.g+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.keyPtr x.mint).toNat
  mintKey : (AccountView.keyPtr x.mint).toNat+32 ≤ (AccountView.dataPtr x.mint).toNat
  stop : (AccountView.dataPtr x.mint).toNat+82 ≤ x.d.toNat
  dKey : (AccountView.keyPtr x.d).toNat = x.d.toNat+8
  dOwner : (AccountView.ownerPtr x.d).toNat = x.d.toNat+40
  dCoin : (x.d+ABI.accLamportsOffset).toNat = x.d.toNat+72
  dData : (AccountView.dataPtr x.d).toNat = x.d.toNat+88
  dEnd : (AccountView.dataPtr x.d).toNat+82 ≤ x.v.toNat
  vKey : (AccountView.keyPtr x.v).toNat = x.v.toNat+8
  vOwner : (AccountView.ownerPtr x.v).toNat = x.v.toNat+40
  vCoin : (x.v+ABI.accLamportsOffset).toNat = x.v.toNat+72
  vData : (AccountView.dataPtr x.v).toNat = x.v.toNat+88
  vEnd : (AccountView.dataPtr x.v).toNat+165 ≤ x.l.toNat
  lKey : (AccountView.keyPtr x.l).toNat = x.l.toNat+8
  lOwner : (AccountView.ownerPtr x.l).toNat = x.l.toNat+40
  lCoin : (x.l+ABI.accLamportsOffset).toNat = x.l.toNat+72
  lData : (AccountView.dataPtr x.l).toNat = x.l.toNat+88
  lEnd : (AccountView.dataPtr x.l).toNat+76 ≤ x.msg.toNat

theorem places (tab : Table s p xs len) (cnt : xs.length = 9) : Places s (layout p xs len) := by
  have a := BankCreationCarry.slot tab (by omega : 0 < xs.length)
  have m := BankCreationCarry.slot tab (by omega : 2 < xs.length)
  have d := BankCreationCarry.slot tab (by omega : 3 < xs.length)
  have v := BankCreationCarry.slot tab (by omega : 5 < xs.length)
  have l := BankCreationCarry.slot tab (by omega : 6 < xs.length)
  have less := boundary tab (by decide : 0 < 2) (by omega) (n := 0) (by decide)
  unfold GovernRoute.data at less
  refine ⟨pay tab (by omega),?_,BankSetupSpace.key tab (Nat.le_refl 2) (by omega),
    boundary tab (by decide : 2 < 3) (by omega) (by decide),d.key,d.owner,d.funds,d.data,
    boundary tab (by decide : 3 < 5) (by omega) (by decide),v.key,v.owner,v.funds,v.data,
    boundary tab (by decide : 5 < 6) (by omega) (by decide),l.key,l.owner,l.funds,l.data,
    BankSetupSpace.message tab (by omega : 6 < xs.length) (by decide)⟩
  change (accPtr p xs 0+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.keyPtr (accPtr p xs 2)).toNat
  rw [a.funds,m.key]
  rw [a.data] at less
  omega

def Free (x : Slots) (q : Ptr) :=
  ¬ inSpanNat (x.g+ABI.accLamportsOffset) 8 q ∧
  ¬ inSpanNat (AccountView.ownerPtr x.d) 130 q ∧
  ¬ inSpanNat (AccountView.ownerPtr x.v) 213 q ∧
  ¬ inSpanNat (AccountView.ownerPtr x.l) 124 q

structure Preserved (s u w z : SvmState) (x : Slots) : Prop where
  domain : BankFrame.same u z x.d (88+82)
  token : BankFrame.same w z x.v (88+165)
  other : ∀ q : Ptr, s.stackSp.toNat ≤ q.toNat → Free x q → z.mem q = s.mem q
  logs : z.logs = s.logs

theorem preserved (place : Places s x) (calls : Calls s x)
    (room : 72 ≤ s.stackSp.toNat) (auth : root x s = .ok () t)
    (op : Trace t u v w z x db ab vb lb) : Preserved s u w z x := by
  obtain ⟨_,f,_⟩ := BankCreationParent.protocol room auth
  obtain ⟨one,stack⟩ := calls.one t u db auth op.domain
  obtain ⟨_,look,_⟩ := BankDomainSearch.read (by omega) op.signer
  have two := (calls.two t u v w db ab vb auth op.domain op.signer op.token).1
  have three := calls.three t u v w z db ab vb lb auth op
  have lev := f.level
  have lev1 := one.stack
  have lev2 := look.level
  have lev3 := two.stack
  obtain ⟨a,b,c,d,_,_,_,dd,de,_,vo,_,vd,ve,_,lo,_⟩ := place
  refine ⟨?_,?_,?_,three.logs.trans (two.logs.trans ((congrArg (fun y => y.2.2.1) look.trace).trans
    (one.logs.trans (congrArg (fun y => y.2.2.1) f.trace))))⟩
  · intro q left right
    exact (three.keep q (by omega) (by unfold Outside inSpanNat;constructor <;> omega)).trans
      ((two.keep q (by omega) (by unfold Outside inSpanNat;constructor <;> omega)).trans
        (look.keep q (by omega)))
  · intro q left right
    exact three.keep q (by omega) (by unfold Outside inSpanNat;constructor <;> omega)
  · intro q high free
    exact (three.keep q (by omega) ⟨free.1,free.2.2.2⟩).trans
      ((two.keep q (by omega) ⟨free.1,free.2.2.1⟩).trans ((look.keep q (by omega)).trans
        ((one.keep q (by omega) ⟨free.1,free.2.1⟩).trans (f.keep q high))))

end Program.BankDomainPlace
