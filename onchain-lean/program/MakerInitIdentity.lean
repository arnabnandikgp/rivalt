import MakerInitProjection

namespace Program.MakerInitIdentity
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

open MakerInitDecision (Effect request Allows)
variable (out : Effect s u post p xs len bb pb)
open MakerInitRead (Images)
open MakerInitProjection (prediction remainder change)
open MakerInitBinding (Registration binds agrees)

def Bound (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (bb pb : UInt8) :=
  let b := BankRegWrite.image s post p xs 1 619
  let a := BankRegWrite.image s post p xs 2 82
  let rt := runtime s e
  (∀ r : Registration, binds r rt b a bb pb ↔ agrees r rt (row s p xs 0) (message s p xs len)) ∧
  MakerShape.Valid b.data 190 ∧ MakerShape.Limits b ∧ Wire.read a.data 50 8 = 0 ∧
  (remainder s p xs e = true ↔ cash post p xs = 0 ∨ rent rt 0 ≤ cash post p xs)

include h four in
theorem bound (yes : request s p xs len e = some (bb,pb))
    (images : Images s post p xs len e bb pb) : Bound s post p xs len e bb pb := by
  have ids := MakerInitBank.distinct h four
  obtain ⟨_,wide⟩ := MakerInitDecision.header yes ids
  have size : 577 ≤ (message s p xs len).length := by rw [message,BankWire.length];exact wide
  obtain ⟨⟨_,_,lookup,price,paid⟩,good⟩ := (MakerInitTerms.admission ids).mp yes
  have ownerFunds := congrArg List.head? images.ledger
  simp only [MakerInitRead.balances,List.head?_cons,Option.some.injEq] at ownerFunds
  unfold Bound
  rw [images.bookImage,images.priceImage]
  refine ⟨?_,MakerInitImage.accepted good,MakerInitImage.limits good _ rfl,
    MakerInitBinding.sequence _ pb,?_⟩
  · intro r
    apply MakerInitBinding.registration size r rfl rfl rfl rfl
    · exact lookup
    · simpa only [MakerInitRule.priceSeeds,CreateListHost.initialized,runtime] using price
  · rw [ownerFunds]
    exact MakerInitTerms.residual paid

end Program.MakerInitIdentity
