import BankListingMap

namespace Program.BankListingPlace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
open CreateList (payer cfg domainPtr marketPtr statePtr system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
variable {v : SvmState} {mb sb : UInt8} {k : Nat}
open BankListingStart BankSetupLedger
open BankListingMap

structure Places (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  payLow : s.stackSp.toNat ≤ (payer p xs+ABI.accLamportsOffset).toNat
  domain : (payer p xs+ABI.accLamportsOffset).toNat+8 ≤ (AccountView.keyPtr (domainPtr p xs)).toNat
  firstKey : (AccountView.keyPtr (domainPtr p xs)).toNat+32 ≤ (AccountView.dataPtr (domainPtr p xs)).toNat
  endDom : (AccountView.dataPtr (domainPtr p xs)).toNat+82 ≤ (marketPtr p xs).toNat
  marketKey : (AccountView.keyPtr (marketPtr p xs)).toNat = (marketPtr p xs).toNat+8
  marketOwner : (AccountView.ownerPtr (marketPtr p xs)).toNat = (marketPtr p xs).toNat+40
  credit : (marketPtr p xs+ABI.accLamportsOffset).toNat = (marketPtr p xs).toNat+72
  marketData : (AccountView.dataPtr (marketPtr p xs)).toNat = (marketPtr p xs).toNat+88
  endMarket : (AccountView.dataPtr (marketPtr p xs)).toNat+83 ≤ (statePtr p xs).toNat
  stateOwner : (AccountView.ownerPtr (statePtr p xs)).toNat = (statePtr p xs).toNat+40
  stateCredit : (statePtr p xs+ABI.accLamportsOffset).toNat = (statePtr p xs).toNat+72
  stateData : (AccountView.dataPtr (statePtr p xs)).toNat = (statePtr p xs).toNat+88
  endState : (AccountView.dataPtr (statePtr p xs)).toNat+51 ≤ (OwnerPair.message p xs).toNat

theorem places (tab : Table s p xs len) (cnt : xs.length = 6) : Places s p xs := by
  have x := BankCreationCarry.slot tab (by omega : 3 < xs.length)
  have y := BankCreationCarry.slot tab (by omega : 4 < xs.length)
  have a := BankCreationCarry.slot tab (by omega : 0 < xs.length)
  have d := BankCreationCarry.slot tab (by omega : 2 < xs.length)
  have less := boundary tab (by decide : 0 < 2) (by omega) (n := 0) (by decide)
  unfold GovernRoute.data at less
  refine ⟨pay tab (by omega),?_,BankSetupSpace.key tab (Nat.le_refl 2) (by omega),
    boundary tab (by decide : 2 < 3) (by omega) (by decide),x.key,x.owner,x.funds,x.data,
    boundary tab (by decide : 3 < 4) (by omega) (by decide),y.owner,y.funds,y.data,
    BankSetupSpace.message tab (by omega : 4 < xs.length) (by decide)⟩
  unfold payer domainPtr
  rw [a.funds,d.key]
  rw [a.data] at less
  omega

def Outside (p : Ptr) (xs : List SerializedAccSpec) (x : Ptr) :=
  ¬ inSpanNat (payer p xs+ABI.accLamportsOffset) 8 x ∧
  ¬ inSpanNat (AccountView.ownerPtr (marketPtr p xs)) 131 x ∧
  ¬ inSpanNat (AccountView.ownerPtr (statePtr p xs)) 99 x

variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh
variable (auth : root p xs len s = .ok () t)
    (one : first t v p xs len mb) (two : second t v w p xs len sb)
include auth one two

theorem retained (x : Ptr) (high : s.stackSp.toNat ≤ x.toNat) (free : Outside p xs x) :
    w.mem x = s.mem x := by
  have a := h.one sh t v mb auth one
  have b := h.two sh t v w mb sb auth one two
  have f := frame h sh auth
  have hi : t.stackSp.toNat ≤ x.toNat := by have := f.level;omega
  exact (b.keep x hi ⟨free.1,free.2.2⟩).trans
    ((a.keep x hi ⟨free.1,free.2.1⟩).trans (f.keep x high))

theorem early {q : Ptr} {bs : Bytes} (im : BytesAt s q bs)
    (lo : (payer p xs+ABI.accLamportsOffset).toNat+8 ≤ q.toNat)
    (hi : q.toNat+bs.length ≤ (AccountView.ownerPtr (marketPtr p xs)).toNat) :
    BytesAt w q bs := by
  obtain ⟨pay,_,_,_,_,mo,_,md,last,so,_⟩ := places (table h sh) sh.fits.1
  apply BankFundMeta.keep im
  intro x left right
  exact retained h sh auth one two x (by omega)
    (by unfold Outside inSpanNat;exact ⟨by omega,by omega,by omega⟩)

omit one two in
theorem setup : t.stackSp.toNat ≤ s.stackSp.toNat := by have := (frame h sh auth).level;omega

theorem marketSame : BankFrame.same v w (marketPtr p xs) (88+83) := by
  have a := h.two sh t v w mb sb auth one two
  obtain ⟨pay,dom,dk,finish,_,_,_,md,last,so,_⟩ := places (table h sh) sh.fits.1
  have level := setup h sh auth
  intro x l r
  exact a.keep x (by change t.stackSp.toNat ≤ _;omega)
    (by change BankSetupMap.Outside (payer p xs) (statePtr p xs) 51 x
        unfold BankSetupMap.Outside inSpanNat
        change ¬ _ ∧ ¬ (_ ≤ _ ∧ _ < _ + 99)
        constructor <;> omega)

end Program.BankListingPlace
