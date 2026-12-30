import MakerInitFrame
import BankListingImage

namespace Program.MakerInitRead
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

def balances (post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [cash post p xs,funds post (dstB p xs),funds post (dstP p xs),funds post (program p xs)]

structure Images (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (bb pb : UInt8) : Prop where
  bookLength : post.readU64 (dstB p xs+ABI.accDataLenOffset) = 619
  bookImage : BankRegWrite.image s post p xs 1 619 = CreateListHost.initialized e
    (row s p xs 1) (bookData (row s p xs 0) (message s p xs len) bb)
  priceLength : post.readU64 (dstP p xs+ABI.accDataLenOffset) = 82
  priceImage : BankRegWrite.image s post p xs 2 82 = CreateListHost.initialized e
    (row s p xs 2) (priceData (row s p xs 1) pb)
  ledger : balances post p xs = [cash s p xs-total (runtime s e),rent (runtime s e) 619,
    rent (runtime s e) 82,funds s (program p xs)]
  conserved : cash post p xs + funds post (dstB p xs) + funds post (dstP p xs) = cash s p xs
  eventLog : post.logs = (OwnerTriple.logged s [configured (row s p xs 0)
    (row s p xs 1) (message s p xs len)]).logs
  outside : ∀ j, s.stackSp.toNat ≤ j.toNat → Outside p xs j → post.mem j = s.mem j

theorem fit (tab : Table s p xs len) {i : Nat} (hi : i < xs.length) :
    (accPtr p xs i).toNat+88 ≤ 2^64 := by
  have pos := (BankTable.bound tab hi).data
  have := (AccountView.dataPtr (accPtr p xs i)).toNat_lt
  omega

include h four sel left right out

theorem readback (size : 577 ≤ len.toNat) : Images s post p xs len e bb pb := by
  have tab := MakerInitBank.table h
  have x := (h.bookCall four sel _ _ left).1
  have y := (h.priceCall four sel _ _ _ _ left right).1
  have valid := MakerInitBank.mapping h four sel
  obtain ⟨perm,bookOut,priceOut,paid⟩ := MakerInitFunds.paid valid left right
  have sys : (coin (program p xs)).toNat+8 ≤ 2^64 := by
    have := fit tab (by omega : 3 < xs.length)
    unfold coin program
    rw [BankSetupSpace.coin tab (by omega)]
    omega
  have st := MakerInitFrame.fixed (MakerInitPlace.layout tab four) x y sys out
  have lenMsg : 577 ≤ (message s p xs len).length := by rw [message,BankWire.length];exact size
  obtain ⟨lb,lp,_⟩ := MakerInitRule.lengths lenMsg (row s p xs 0) (row s p xs 1) bb pb
  have head := BankListingImage.dest (e := e) (s := s) (i := 1) (xs := xs) (p := p)
    bookOut st.bookHeader (fit tab (by omega)) out.image lb
  have tail := BankListingImage.dest (e := e) (s := s) (i := 2) (xs := xs) (p := p)
    priceOut st.priceHeader (fit tab (by omega)) out.priceImage lp
  have bookFunds : funds post (dstB p xs) = rent (runtime s e) 619 := by
    exact (congrArg UInt64.toNat (BankFrame.word st.bookHeader
      (fit tab (i := 1) (by omega)) 72 (by decide))).trans bookOut.credit
  have priceFunds : funds post (dstP p xs) = rent (runtime s e) 82 := by
    exact (congrArg UInt64.toNat (BankFrame.word st.priceHeader
      (fit tab (i := 2) (by omega)) 72 (by decide))).trans priceOut.credit
  have debit : cash post p xs = cash s p xs-total (runtime s e) := st.ownerFunds.trans paid
  refine ⟨head.1,head.2,tail.1,tail.2,?_,?_,?_,st.outside⟩
  · rw [balances,debit,bookFunds,priceFunds,st.sysFunds]
  · have enough : total (runtime s e) ≤ cash s p xs := perm.2.2.2.2
    rw [debit,bookFunds,priceFunds, Nat.add_assoc]
    exact Nat.sub_add_cancel enough
  · have ev := out.eventLog
    simp only [traceOf,Prod.mk.injEq] at ev
    rw [ev.2.2.1]
    simp only [OwnerTriple.logged,y.logs,x.logs]

end Program.MakerInitRead
