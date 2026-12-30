import MakerInitStop
import BankCreateReturn

namespace Program.MakerInitCalls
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
open MakerInitPlace (Layout coin own op Outside)
variable (h : MakerInitBank.Context s p xs len e keys) (four : xs.length = 4)
    (sel : Selected s p xs len)
    (left : one s t p xs len bb) (right : two t u p xs len pb)

open BankCreateAttempt (Reached Addressed)
open MakerInitSeeds (bookArgs priceArgs)
open MakerInitFunds (bookMap priceMap)

def Tried (s args : SvmState) (owner dst sys pid count space : Ptr) :=
  ∃ bump t w ix fee, Create.fresh owner dst sys s = .ok () s ∧
    MakerInit.derive dst pid (base s) count args = .ok bump t ∧
    CreateInvoke.Prepared t w owner dst sys pid space ix fee ∧ fee.toNat = cost s space ∧
    ((∃ v, sysInvokeSignedC ix (ix+72) 2 (base s+96) 1 w = .ok 0 v) ↔ fee.toNat ≤ funds s owner)

theorem tried (m : Mapping s args owner dst sys pid (base s) count space e who a system seeds) :
    Tried s args owner dst sys pid count space ↔ Addressed e who a system seeds := by
  rw [← BankCreateAttempt.reaches m]
  constructor
  · rintro ⟨b,t,w,ix,fee,ready,found,prep,price,result⟩
    exact ⟨b,t,w,ix,fee,ready,MakerInitSeeds.derived.mp found,prep,price,result⟩
  · rintro ⟨b,t,w,ix,fee,step⟩
    exact ⟨b,t,w,ix,fee,step.ready,MakerInitSeeds.derived.mpr step.found,
      step.prepared,step.price,step.result⟩

abbrev bookTried (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  Tried s (bookArgs s (actor p xs) (ixPtr p xs)) (actor p xs) (dstB p xs)
    (program p xs) (pidPtr p xs len) 3 619

def priceTried (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  ∃ bb t, first p xs len s = .ok bb t ∧
    Tried t (priceArgs t (dstB p xs)) (actor p xs) (dstP p xs)
      (program p xs) (pidPtr p xs len) 2 82

abbrev bookReady (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) :=
  Addressed e (row s p xs 0) (row s p xs 1) (row s p xs 3)
    (MakerInitRule.bookSeeds (row s p xs 0) (message s p xs len))

abbrev priceReady (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env) :=
  Addressed e (row s p xs 0) (row s p xs 2) (row s p xs 3)
    (MakerInitRule.priceSeeds (row s p xs 1))

include h four sel

theorem attempts :
    (bookTried s p xs len ↔ bookReady s p xs len e) ∧
    (priceTried s p xs len ↔ bookReady s p xs len e ∧
      rent (runtime s e) 619 ≤ cash s p xs ∧ priceReady s p xs e) := by
  have bank := MakerInitBank.mapping h four sel
  have book := bookMap bank
  have charge : cost s 619 = rent (runtime s e) 619 := MakerInitFunds.charge s e 619
  refine ⟨tried book,?_⟩
  constructor
  · rintro ⟨bb,t,op,trial⟩
    have x := (MakerInitOpen.first bank.first).mp op
    obtain ⟨ready,enough⟩ := (BankCreateReturn.accepted book).mp ⟨bb,t,x⟩
    rw [charge] at enough
    exact ⟨ready,enough,(tried (priceMap bank x)).mp trial⟩
  · rintro ⟨ready,enough,price⟩
    obtain ⟨bb,t,x⟩ := (BankCreateReturn.accepted book).mpr ⟨ready,by rw [charge];exact enough⟩
    exact ⟨bb,t,(MakerInitOpen.first bank.first).mpr x,(tried (priceMap bank x)).mpr price⟩

theorem both :
    (∃ bb t pb u, first p xs len s = .ok bb t ∧ second p xs len t = .ok pb u) ↔
      bookReady s p xs len e ∧ priceReady s p xs e ∧ total (runtime s e) ≤ cash s p xs := by
  have bank := MakerInitBank.mapping h four sel
  constructor
  · rintro ⟨bb,t,pb,u,o1,o2⟩
    have x := (MakerInitOpen.first bank.first).mp o1
    have y := (MakerInitOpen.second (bank.second _ _ x)).mp o2
    obtain ⟨rb,ra,k,l,paid⟩ := (MakerInitFunds.paid bank x y).1
    exact ⟨⟨rb,bb,k⟩,⟨ra,pb,l⟩,paid⟩
  · rintro ⟨⟨rb,bb,k⟩,⟨ra,pb,l⟩,paid⟩
    obtain ⟨t,u,x,y⟩ := MakerInitFunds.funded bank ⟨rb,ra,k,l,paid⟩
    exact ⟨bb,t,pb,u,(MakerInitOpen.first bank.first).mpr x,
      (MakerInitOpen.second (bank.second _ _ x)).mpr y⟩

end Program.MakerInitCalls
