import ProducerPosted

namespace Program.ProducerLedger
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankWire (message)
open BankTable (descriptor)
open MakerWire (row)
open MakerRoute (num countEq)
open CreateBank (funds)
open FirmEnrollOpen (runtime)
variable {s t u v w post : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {env : Governance.Env} {addr : List Bytes → Option Key} {keys : Nat → Key}
    {mb rb : UInt8}
open ProducerRoute
open BankTable (Table)
open BankSetupMap (Service Call Outside)
open ProducerPlan (rows money Front)
open GovernInput GovernCheck
variable {i j n used : Nat}
open ProducerFront (Prepared)
open ProducerServices (Services balance)
open ProducerScope (Scope Away retained together later)
open ProducerApproval (gateApproval verify Approved)
variable (h : Services s p len xs env addr) (many : 9 ≤ xs.length)
    (front : Prepared s p xs len env addr)
    (a : openMargin p len xs s = .ok mb t) (b : openReg p len xs t = .ok rb u)
open ProducerLayout (marginImage registrationImage)
variable (ok : late p len xs u = .ok () v) (saved : finish p xs mb rb v = .ok () post)
open CreateBank (cost Allocated)
open ProducerRegistration (allocated firstCall bothCalls attempts funded)
open ProducerLate (Checks)

abbrev slots (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  rows (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3) (row s p xs 4)
    (row s p xs 5) (row s p xs 6) (row s p xs 7) (row s p xs 8) []

def balances (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [funds s (accPtr p xs 0),funds s (payer p xs),funds s (cfg p xs),funds s (dom p xs),
    funds s (margin p xs),funds s (reg p xs),funds s (producer p xs),funds s (code p xs),
    funds s (system p xs)]

def result (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  (rows (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3)
    (BankRegWrite.image s post p xs 4 1698) (BankRegWrite.image s post p xs 5 215)
    (row s p xs 6) (row s p xs 7) (row s p xs 8) [],balances post p xs)

def ledger (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  [funds s (accPtr p xs 0),funds s (payer p xs) - (cost s 1698 + cost s 215),
    funds s (cfg p xs),funds s (dom p xs),cost s 1698,cost s 215,
    funds s (producer p xs),funds s (code p xs),funds s (system p xs)]

structure Written (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (len : Ptr) (rt : FirmWriteRule.Runtime) (mb rb : UInt8) : Prop where
  scope : Scope s post p xs
  msize : post.readU64 (margin p xs+ABI.accDataLenOffset) = 1698
  rsize : post.readU64 (reg p xs+ABI.accDataLenOffset) = 215
  cap : BankRegWrite.image s post p xs 4 1698 = allocated rt (row s p xs 4) (marginImage s p xs len mb)
  registration : BankRegWrite.image s post p xs 5 215 =
    allocated rt (row s p xs 5) (registrationImage s p xs len rb)
  money : balances post p xs = ledger s p xs
  logs : post.logs = s.logs

theorem record {bs : Bytes} {size : Ptr} {who : Key} {cash fee : Nat}
    {rt : FirmWriteRule.Runtime} (tab : Table s p xs len) (idx : i < xs.length)
    (fixed : BankFrame.same t post (accPtr p xs i) 88)
    (alloc : Allocated t (payer p xs) (accPtr p xs i) (program p xs len) size who
      rt.env.clearing cash fee)
    (im : BytesAt post (AccountView.dataPtr (accPtr p xs i)) bs) (width : bs.length = size.toNat) :
    post.readU64 (accPtr p xs i+ABI.accDataLenOffset) = size ∧
    funds post (accPtr p xs i) = fee ∧ BankRegWrite.image s post p xs i size =
      allocated rt (row s p xs i) bs := by
  have fit := MakerInitRead.fit tab idx
  have owner : readPubkey post (AccountView.ownerPtr (accPtr p xs i)) =
      readPubkey t (AccountView.ownerPtr (accPtr p xs i)) := BankFrame.pubkey fixed fit 40 (by decide)
  have id : BankWire.identity (readPubkey t (AccountView.ownerPtr (accPtr p xs i))) = rt.env.clearing :=
    (AccountImage.keyEq (BankWire.stored alloc.owner.above alloc.owner.bytes.fits).bytes.data
      alloc.owner.bytes.data).mp rfl
  have image := BankWire.readback _ _ _ im
  rw [width] at image
  refine ⟨(BankFrame.word fixed fit 80 (by decide)).trans alloc.length,
    (congrArg UInt64.toNat (BankFrame.word fixed fit 72 (by decide))).trans alloc.credit,?_⟩
  unfold BankRegWrite.image
  dsimp only
  rw [owner,id,image]
  rfl

include h many a b front ok saved

theorem readback : Written s post p xs len (runtime s env addr) mb rb := by
  have tab := h.initial.tab
  have ctx := ProducerServices.rent h many front
  have m := (ProducerRent.charge ctx a).2
  have r := (ProducerRent.chargeBoth ctx a b).2
  have image := ProducerPosted.effect h many front a b ok saved
  have scope := ProducerPosted.posted h many front a b ok saved
  have wide := ((ProducerLate.spec h many front a b).iff.mp ⟨v,ok⟩).2.1
  have sizes := ProducerRegistrationEffect.lengths (ix := message s p xs len)
    (by rw [message,BankWire.length];exact wide) (row s p xs 1) (row s p xs 3)
    (row s p xs 4) (row s p xs 6) (row s p xs 7) mb rb
  obtain ⟨ml,mc,mw⟩ := record (rt := runtime s env addr) tab (i := 4) (by omega)
    scope.marginHeader m image.margin sizes.1
  obtain ⟨rl,rc,rw⟩ := record (rt := runtime s env addr) tab (i := 5) (by omega)
    scope.regHeader r image.registration sizes.2
  refine ⟨scope.scope,ml,rl,mw,rw,?_,scope.logs⟩
  have other (i : Nat) (hi : i < xs.length) (a : i ≠ 1) (b : i ≠ 4) (c : i ≠ 5) :=
    (retained tab many hi a b c scope.scope).2
  rw [balances,ledger,scope.debit,r.debit,Nat.sub_sub]
  unfold margin reg cfg dom producer code system
  rw [mc,rc,other 0 (by omega) (by decide) (by decide) (by decide),
    other 2 (by omega) (by decide) (by decide) (by decide),
    other 3 (by omega) (by decide) (by decide) (by decide),
    other 6 (by omega) (by decide) (by decide) (by decide),
    other 7 (by omega) (by decide) (by decide) (by decide),
    other 8 (by omega) (by decide) (by decide) (by decide)]

end Program.ProducerLedger
