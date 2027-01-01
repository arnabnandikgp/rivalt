import MakerInitBank

namespace Program.MakerInitPlace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open BankSetupSearch (base Scratch)
open CreateSingle (Opened Mapping Permitted)
open CreateBank (Allocated cost funds)
variable {pid sys dst count space : Ptr} {system : Raw} {seeds : List Bytes}
    {e : Governance.Env} {args post v : SvmState} {bump : UInt8}

open BankTable (descriptor Table)
open BankWire (message)
open MakerWire (row)
variable {p len : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}

open MakerInitRoute (actor dstB dstP program first second finish Selected)
open MakerInitFunds (runtime)
open BankSetupMap (Service Call)
open MakerDynamic (name data)
open MakerInitBank (ixPtr pidPtr one two bill accounts cash)
open MakerInitPlan (submitted total)

abbrev coin (q : Ptr) := q+ABI.accLamportsOffset
abbrev own (q : Ptr) := AccountView.ownerPtr q
abbrev op (p : Ptr) (xs : List SerializedAccSpec) := coin (actor p xs)

structure Layout (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Prop where
  ownerLow : s.stackSp.toNat ≤ (name (actor p xs)).toNat
  payLow : s.stackSp.toNat ≤ (op p xs).toNat
  ownerKey : (name (actor p xs)).toNat+32 ≤ (data (dstB p xs)).toNat
  bookLow : (op p xs).toNat+8 ≤ (dstB p xs).toNat
  keyB : (name (dstB p xs)).toNat = (dstB p xs).toNat+8
  ownB : (own (dstB p xs)).toNat = (dstB p xs).toNat+40
  coinB : (coin (dstB p xs)).toNat = (dstB p xs).toNat+72
  dataB : (data (dstB p xs)).toNat = (dstB p xs).toNat+88
  priceLow : (data (dstB p xs)).toNat+619 ≤ (dstP p xs).toNat
  ownP : (own (dstP p xs)).toNat = (dstP p xs).toNat+40
  coinP : (coin (dstP p xs)).toNat = (dstP p xs).toNat+72
  dataP : (data (dstP p xs)).toNat = (dstP p xs).toNat+88
  systemLow : (data (dstP p xs)).toNat+82 ≤ (coin (program p xs)).toNat
  signedLow : (data (dstP p xs)).toNat+82 ≤ (ixPtr p xs).toNat

def Outside (p : Ptr) (xs : List SerializedAccSpec) (j : Ptr) :=
  ¬inSpanNat (op p xs) 8 j ∧ ¬inSpanNat (own (dstB p xs)) 667 j ∧
    ¬inSpanNat (own (dstP p xs)) 130 j

theorem layout (tab : Table s p xs len) (four : xs.length = 4) : Layout s p xs := by
  have o := BankCreationCarry.slot tab (by omega : 0 < xs.length)
  have b := BankCreationCarry.slot tab (by omega : 1 < xs.length)
  have a := BankCreationCarry.slot tab (by omega : 2 < xs.length)
  have y := BankCreationCarry.slot tab (by omega : 3 < xs.length)
  have left := BankSetupSpace.boundary tab (by decide : 0 < 1) (by omega) (n:=0) (by decide)
  have right := BankSetupSpace.boundary tab (by decide : 2 < 3) (by omega) (n:=82) (by decide)
  unfold GovernRoute.data at left right
  refine ⟨?_,BankSetupSpace.pay tab (by omega),BankSetupSpace.key tab (by decide) (by omega),?_,
    b.key,b.owner,b.funds,b.data,BankSetupSpace.boundary tab (by decide) (by omega) (by decide),
    a.owner,a.funds,a.data,?_,BankSetupSpace.message tab (by omega) (by decide)⟩
  · unfold name actor
    rw [o.key]
    have := tab.below
    have := o.low
    omega
  · unfold op coin actor dstB
    rw [o.funds]
    rw [o.data] at left
    omega
  · unfold coin program data dstP
    rw [y.funds]
    omega

theorem keep (x : Call s t (actor p xs) (dstB p xs) 619)
    (y : Call t u (actor p xs) (dstP p xs) 82)
    (j : Ptr) (hi : s.stackSp.toNat ≤ j.toNat) (out : Outside p xs j) : u.mem j = s.mem j :=
  (y.keep j (Nat.le_trans x.stack hi) ⟨out.1,out.2.2⟩).trans (x.keep j hi ⟨out.1,out.2.1⟩)

end Program.MakerInitPlace
