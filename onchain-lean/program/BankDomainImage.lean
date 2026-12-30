import BankDomainRead

namespace Program.BankDomainImage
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
open BankDomainMap BankDomainPlace BankDomainServices

variable {dc vc lc : Bytes}
structure Image (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (dc vc lc : Bytes) : Prop where
  outside : ∀ q : Ptr, s.stackSp.toNat ≤ q.toNat → Free (layout p xs len) q → post.mem q = s.mem q
  logs : post.logs = s.logs
  dSize : post.readU64 (accPtr p xs 3+ABI.accDataLenOffset) = 82
  vSize : post.readU64 (accPtr p xs 5+ABI.accDataLenOffset) = 165
  lSize : post.readU64 (accPtr p xs 6+ABI.accDataLenOffset) = 76
  domain : BankRegWrite.image s post p xs 3 82 = initialized e.runtime.clearing (row s p xs 3) dc
  token : BankRegWrite.image s post p xs 5 165 = initialized e.runtime.token (row s p xs 5) vc
  ledger : BankRegWrite.image s post p xs 6 76 = initialized e.runtime.clearing (row s p xs 6) lc

theorem dest {key : Key} {bs : Bytes}
    (own : Address.Stored w (AccountView.ownerPtr (accPtr p xs i)) key)
    (size : w.readU64 (accPtr p xs i+ABI.accDataLenOffset) = n)
    (head : BankFrame.same w post (accPtr p xs i) 88)
    (bound : (accPtr p xs i).toNat+88 ≤ 2^64)
    (data : BytesAt post (AccountView.dataPtr (accPtr p xs i)) bs)
    (sz : bs.length = n.toNat) :
    post.readU64 (accPtr p xs i+ABI.accDataLenOffset) = n ∧
    BankRegWrite.image s post p xs i n = initialized key (row s p xs i) bs := by
  have owner : readPubkey post (AccountView.ownerPtr (accPtr p xs i)) =
      readPubkey w (AccountView.ownerPtr (accPtr p xs i)) :=
    BankFrame.pubkey head bound 40 (by decide)
  have prog : BankWire.identity (readPubkey w (AccountView.ownerPtr (accPtr p xs i))) = key :=
    (AccountImage.keyEq (BankWire.stored own.above own.bytes.fits).bytes.data own.bytes.data).mp rfl
  have bytes : BankWire.bytes post (AccountView.dataPtr (accPtr p xs i)) n.toNat = bs := by
    rw [← sz]
    exact BankWire.readback _ _ _ data
  exact ⟨(BankFrame.word head bound 80 (by decide)).trans size,by
    simp only [BankRegWrite.image,initialized,owner,prog,bytes]⟩

theorem heads (space : Places s x) (f : Preserved s u w z x)
    (save : CreateDomainWrite.Saved z post x dc vc lc) (dx : dc.length = 82) (lx : lc.length = 76) :
    (∀ q : Ptr, s.stackSp.toNat ≤ q.toNat → Free x q → post.mem q = s.mem q) ∧
    post.logs = s.logs ∧ BankFrame.same u post x.d 88 ∧ BankFrame.same w post x.v 88 ∧
    BankFrame.same z post x.l 88 := by
  have hold := save.writes.frame
  rw [dx,lx] at hold
  obtain ⟨_,_,_,_,_,d,_,dd,de,_,_,_,vd,ve,_,l,_,ld,le⟩ := space
  have logs : post.logs = z.logs := congrArg (fun y => y.2.2.1) save.writes.quiet
  refine ⟨?_,logs.trans f.logs,?_,?_,?_⟩
  · intro q high free
    have eq := f.other q high free
    unfold Free inSpanNat at free
    exact (hold q (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)).trans eq
  · intro q lo hi
    exact (hold q (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)).trans
      (f.domain q lo (by omega))
  · intro q lo hi
    exact (hold q (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)).trans
      (f.token q lo (by omega))
  · intro q lo hi
    exact hold q (by unfold inSpanNat;omega) (by unfold inSpanNat;omega)

theorem result (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
    (auth : root (layout p xs len) s = .ok () t)
    (op : Trace t u v w z (layout p xs len) db ab vb lb)
    (save : CreateDomainWrite.Saved z post (layout p xs len) dc vc lc)
    (dx : dc.length = 82) (vx : vc.length = 165) (lx : lc.length = 76) :
    Image s post p xs len e dc vc lc := by
  have tab := table h sh
  have cnt : xs.length = 9 := sh.fits.1
  have space := places tab cnt
  have hold := BankDomainPlace.preserved space h.calls (Nat.le_trans (by decide) h.room) auth op
  obtain ⟨out,logs,d,v,l⟩ := heads space hold save dx lx
  have paid := (CreateDomainFlow.paid (mapping h sh auth) op).2
  have bound (i : Nat) (idx : i < xs.length) : (accPtr p xs i).toNat+88 ≤ 2^64 := by
    have pos := (BankCreationCarry.slot tab idx).data
    have hi := (AccountView.dataPtr (accPtr p xs i)).toNat_lt
    omega
  obtain ⟨ds,di⟩ := dest (s := s) paid.domain.owner paid.domain.length d
    (bound 3 (by omega)) save.writes.left dx
  obtain ⟨vs,vi⟩ := dest (s := s) paid.image.owner paid.image.size v (bound 5 (by omega)) save.token vx
  obtain ⟨ls,li⟩ := dest (s := s) paid.ledger.owner paid.ledger.length l
    (bound 6 (by omega)) save.writes.right lx
  exact ⟨out,logs,ds,vs,ls,di,vi,li⟩

end Program.BankDomainImage
