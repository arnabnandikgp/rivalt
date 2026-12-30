import BankRegDecision

namespace Program.BankRegWrite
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

/- Write sets after allocation. A zero parent extent rules out any
write to the parent. Logging may use scratch below the caller input. -/
structure Store (w post : SvmState) (parent dst : Ptr) (extent : Nat) (bs : Bytes)
    (events : List Bytes) : Prop where
  data : BytesAt post (AccountView.dataPtr dst) bs
  keep : ∀ k : Ptr, w.stackSp.toNat ≤ k.toNat →
    ¬ inSpanNat (AccountView.dataPtr parent) extent k →
    ¬ inSpanNat (AccountView.dataPtr dst) bs.length k → post.mem k = w.mem k
  logs : post.logs = (OwnerTriple.logged w events).logs

variable {parent dst : Ptr} {extent : Nat}

theorem single (save : StoreImage.Updated w post (AccountView.dataPtr dst) bs) :
    Store w post parent dst 0 bs [] :=
  ⟨save.data,fun k _ _ no => save.frame k no,by
    rw [OwnerTriple.noneLogged]
    exact congrArg (fun v => v.2.2.1) save.quiet⟩

theorem both (save : OwnerDual.Both w post (AccountView.dataPtr parent)
    (AccountView.dataPtr dst) par bs) (len : par.length = 34) :
    Store w post parent dst 34 bs [] :=
  ⟨save.right,fun k _ no out => save.frame k (by rw [len];exact no) out,by
    rw [OwnerTriple.noneLogged]
    exact congrArg (fun v => v.2.2.1) save.quiet⟩

theorem event {ev : Bytes} (save : OwnerDual.Both w u (AccountView.dataPtr parent)
    (AccountView.dataPtr dst) par bs) (len : par.length = 34)
    (sp : u.stackSp = w.stackSp) (above : w.stackSp.toNat ≤ (AccountView.dataPtr dst).toNat)
    (emitted : GovernEmit.Emits u post ev) :
    Store w post parent dst 34 bs [ev] := by
  have prior : u.logs = w.logs := congrArg (fun v => v.2.2.1) save.quiet
  have log : post.logs = (OwnerTriple.logged u [ev]).logs := congrArg (fun v => v.2.2.1) emitted.trace
  refine ⟨⟨save.right.fits,?_⟩,?_,by simp only [log,OwnerTriple.logged,prior]⟩
  · intro j hj
    have fit := save.right.fits
    have atPtr : (AccountView.dataPtr dst+UInt64.ofNat j).toNat =
        (AccountView.dataPtr dst).toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
    rw [emitted.keep _ (by rw [sp];omega),save.right.data]
  · intro k high no out
    exact (emitted.keep k (by rw [sp];exact high)).trans (save.frame k (by rw [len];exact no) out)

def image (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) (n : Ptr) : Raw :=
  let old := row s p xs i
  let owner := identity (readPubkey post (AccountView.ownerPtr (accPtr p xs i)))
  {old with
    account := {old.account with program := owner}
    data := bytes post (AccountView.dataPtr (accPtr p xs i)) n.toNat}

def Only (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat)
    (n : Ptr) (extent : Nat) :=
  ∀ k : Ptr, s.stackSp.toNat ≤ k.toNat → Outside (accPtr p xs 0) (accPtr p xs i) n k →
    ¬ inSpanNat (AccountView.dataPtr (accPtr p xs 1)) extent k → post.mem k = s.mem k

variable (tab : Table s p xs len) (idx : i < xs.length)
    (auth : Frame s t used) (call : Call t w (accPtr p xs 0) (accPtr p xs i) n)
    (save : Store w post (accPtr p xs 1) (accPtr p xs i) extent bs events)
include tab idx auth call save

theorem frame (sz : bs.length = n.toNat) :
    Only s post p xs i n extent ∧ post.logs = (OwnerTriple.logged s events).logs := by
  have lev := auth.level
  have low := call.stack
  have quiet : t.logs = s.logs := congrArg (fun v => v.2.2.1) auth.trace
  refine ⟨?_,by simp only [save.logs,OwnerTriple.logged,call.logs,quiet]⟩
  intro k high away no
  have outside : ¬ inSpanNat (AccountView.dataPtr (accPtr p xs i)) bs.length k := by
    have bound := away.2
    unfold inSpanNat at bound ⊢
    rw [BankSetupRegion.owner tab idx] at bound
    rw [sz,(BankTable.bound tab idx).data]
    omega
  exact (save.keep k (by omega) no outside).trans
    ((call.keep k (by omega) away).trans (auth.keep k high))

theorem header {payer : Key} {cash fee : Nat} (sz : bs.length = n.toNat)
    (left : 1 < i) (small : extent ≤ 34)
    (alloc : Allocated w (accPtr p xs 0) (accPtr p xs i) (OwnerPair.program p xs len) n
      payer e.runtime.clearing cash fee) :
    post.readU64 (accPtr p xs i + ABI.accDataLenOffset) = n ∧
    image s post p xs i n =
      {(row s p xs i) with account := {(row s p xs i).account with program := e.runtime.clearing},data := bs} := by
  have lev := auth.level
  have low := call.stack
  have lo := (bound tab idx).base
  have sp := tab.below
  have off := (bound tab idx).data
  have sep := boundary tab left idx (n := 34) (by decide)
  unfold GovernRoute.data at sep
  have room : (accPtr p xs i).toNat+88 ≤ 2^64 := by
    have := (AccountView.dataPtr (accPtr p xs i)).toNat_lt
    omega
  have same : BankFrame.same w post (accPtr p xs i) 88 := by
    intro k first last
    exact save.keep k (by omega) (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)
  refine ⟨(BankFrame.word same room 80 (by decide)).trans alloc.length,?_⟩
  have owner : readPubkey post (AccountView.ownerPtr (accPtr p xs i)) =
      readPubkey w (AccountView.ownerPtr (accPtr p xs i)) :=
    BankFrame.pubkey same room 40 (by decide)
  have program : identity (readPubkey w (AccountView.ownerPtr (accPtr p xs i))) = e.runtime.clearing :=
    (AccountImage.keyEq (BankWire.stored alloc.owner.above alloc.owner.bytes.fits).bytes.data
      alloc.owner.bytes.data).mp rfl
  have data : bytes post (AccountView.dataPtr (accPtr p xs i)) n.toNat = bs := by
    rw [← sz]
    exact BankWire.readback _ _ _ save.data
  simp only [image,owner,program,data]

end Program.BankRegWrite
