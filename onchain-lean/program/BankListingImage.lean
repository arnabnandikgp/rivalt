import BankListingRead

namespace Program.BankListingImage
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
open BankListingPlace

open BankListingRead
variable {dom m st : Bytes}

def changed (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  {(row s p xs 2) with data := BankWire.bytes post (AccountView.dataPtr (domainPtr p xs)) 82}

def Image (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec)
    (e : Env) (dom m st : Bytes) :=
  (∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → BankListingPlace.Outside p xs x →
    ¬ inSpanNat (AccountView.dataPtr (domainPtr p xs)) 82 x → post.mem x = s.mem x) ∧
  post.logs = s.logs ∧
  post.readU64 (marketPtr p xs+ABI.accDataLenOffset) = 83 ∧
  post.readU64 (statePtr p xs+ABI.accDataLenOffset) = 51 ∧
  changed s post p xs = {(row s p xs 2) with data := dom} ∧
  BankRegWrite.image s post p xs 3 83 = CreateListHost.initialized e (row s p xs 3) m ∧
  BankRegWrite.image s post p xs 4 51 = CreateListHost.initialized e (row s p xs 4) st

theorem dest {cash fee : Nat} {key : Key} {bs : Bytes}
    (alloc : Allocated w (payer p xs) (accPtr p xs i) (OwnerPair.program p xs len) n
      key e.runtime.clearing cash fee)
    (head : BankFrame.same w post (accPtr p xs i) 88)
    (bound : (accPtr p xs i).toNat+88 ≤ 2^64)
    (data : BytesAt post (AccountView.dataPtr (accPtr p xs i)) bs)
    (sz : bs.length = n.toNat) :
    post.readU64 (accPtr p xs i+ABI.accDataLenOffset) = n ∧
    BankRegWrite.image s post p xs i n = CreateListHost.initialized e (row s p xs i) bs := by
  have owner : readPubkey post (AccountView.ownerPtr (accPtr p xs i)) =
      readPubkey w (AccountView.ownerPtr (accPtr p xs i)) :=
    BankFrame.pubkey head bound 40 (by decide)
  have prog : BankWire.identity (readPubkey w (AccountView.ownerPtr (accPtr p xs i))) =
      e.runtime.clearing :=
    (AccountImage.keyEq (BankWire.stored alloc.owner.above alloc.owner.bytes.fits).bytes.data
      alloc.owner.bytes.data).mp rfl
  have bytes : BankWire.bytes post (AccountView.dataPtr (accPtr p xs i)) n.toNat = bs := by
    rw [← sz]
    exact BankWire.readback _ _ _ data
  exact ⟨(BankFrame.word head bound 80 (by decide)).trans alloc.length,by
    simp only [BankRegWrite.image,CreateListHost.initialized,owner,prog,bytes]⟩

variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh
variable (auth : root p xs len s = .ok () t)
    (one : first t v p xs len mb) (two : second t v w p xs len sb)
include auth one two

theorem result (save : CreateListWrite.Saved w post (payer p xs) (domainPtr p xs)
    (marketPtr p xs) (statePtr p xs) dom m st) (dx : dom.length = 82)
    (mx : m.length = 83) (sx : st.length = 51) :
    Image s post p xs e dom m st := by
  have hold := save.outside
  rw [dx,mx,sx] at hold
  have prev := marketSame h sh auth one two
  obtain ⟨_,a,d,_⟩ := CreateListBank.paid (mapping h sh auth) one two
  obtain ⟨pay,domLo,dk,finish,_,mo,_,md,last,so,_,sd,tail⟩ := places (table h sh) sh.fits.1
  have lim := (OwnerPair.message p xs).toNat_lt
  have left : BankFrame.same v post (marketPtr p xs) 88 := by
    intro x lo hi
    exact (hold x (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
      (by unfold inSpanNat;omega)).trans (prev x lo (by omega))
  have right : BankFrame.same w post (statePtr p xs) 88 := by
    intro x lo hi
    exact hold x (by unfold inSpanNat;omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  obtain ⟨lm,im⟩ := dest (s := s) (e := e) (i := 3) a left
    (by change (marketPtr p xs).toNat+88 ≤ _;omega) save.market mx
  obtain ⟨ls,is⟩ := dest (s := s) (e := e) (i := 4) d right
    (by change (statePtr p xs).toNat+88 ≤ _;omega) save.state sx
  have f := frame h sh auth
  have logs : post.logs = w.logs := congrArg (fun z => z.2.2.1) save.quiet
  have initial : t.logs = s.logs := congrArg (fun z => z.2.2.1) f.trace
  refine ⟨?_,logs.trans ((h.two sh t v w mb sb auth one two).logs.trans
    ((h.one sh t v mb auth one).logs.trans initial)),lm,ls,?_,im,is⟩
  · intro x high free no
    have keep := retained h sh auth one two x high free
    unfold BankListingPlace.Outside inSpanNat at free
    exact (hold x no (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)).trans keep
  · have bytes := BankWire.readback _ _ _ save.domain
    rw [dx] at bytes
    rw [changed,bytes]

end Program.BankListingImage
