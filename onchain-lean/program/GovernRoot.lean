import GovernLookup

namespace Program.GovernRoot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput GovernCheck GovernLookup

/-! Link the signer and both parent records. Neither the permission
nor an accepting address response is an input premise. -/

def start (g p pid : Ptr) : SolanaM Unit := do
  requireNonDup g
  requireSigner g
  Govern.record p pid 42 0x288348732b65272d

def next (g p d pid : Ptr) : SolanaM Unit := do
  requireKeyEq (AccountView.dataPtr p+10) (AccountView.keyPtr g)
  Govern.record d pid 82 0x1b7329923fe7bfa7

theorem parts (g p d pid : Ptr) :
    Govern.authority g p d pid = (do
      start g p pid
      protocolKey p pid
      next g p d pid
      domainKey d pid : SolanaM Unit) := by
  simp only [start,protocolKey,next,GovernRole.assoc]
  rfl

structure Linked (s : SvmState) (g p d pid : Ptr) (e : Env) (gov cfg dom : Raw) : Prop where
  room : 160 ≤ s.stackSp.toNat
  id : Address.Stored s pid e.runtime.clearing
  signer : s.mem g = ABI.nonDupMarker
  signed : s.readU8 (g+ABI.accIsSignerOffset) ≠ 0 ↔ gov.signer = true
  owner : Address.Stored s (AccountView.keyPtr g) gov.account.key
  config : Image s p cfg
  domainImage : Image s d dom
  sizeP : cfg.data.length = 42
  sizeD : dom.data.length = 82
  protocol : Derives e cfg [[99,102,103]] (protocolResult s p pid)
  domain : ∀ t, protocolKey p pid s = .ok () t →
    Derives e dom [[100,111,109,97,105,110],field dom 10 2] (domainResult t d pid)

theorem first {s : SvmState} {g p d pid : Ptr} {e : Env} {gov cfg dom : Raw}
    (link : Linked s g p d pid e gov cfg dom) (t : SvmState) :
    start g p pid s = .ok () t ↔
      (gov.signer = true ∧ Header e cfg 42 0x288348732b65272d) ∧ t = s := by
  have guard := GovernInput.record (e := e) (t := t) link.config link.id 42 0x288348732b65272d
    link.sizeP (by rw [link.sizeP];decide)
  simp only [start,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireSigner_ok_iff]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,_,⟨sig,rfl⟩,ok⟩
    exact ⟨⟨link.signed.mp sig,(guard.mp ok).1⟩,(guard.mp ok).2⟩
  · rintro ⟨⟨signed,h⟩,rfl⟩
    exact ⟨_,⟨link.signer,rfl⟩,_,⟨link.signed.mpr signed,rfl⟩,guard.mpr ⟨h,rfl⟩⟩

theorem second {s t : SvmState} {g p d pid : Ptr} {e : Env} {gov cfg dom : Raw}
    (link : Linked s g p d pid e gov cfg dom) (frame : Frame s t 72) (u : SvmState) :
    next g p d pid t = .ok () u ↔
      (key cfg 10 = gov.account.key ∧ Header e dom 82 0x1b7329923fe7bfa7) ∧ u = t := by
  have keyEq : readPubkey t (AccountView.dataPtr p+10) = readPubkey t (AccountView.keyPtr g) ↔
      key cfg 10 = gov.account.key := GovernInput.linked (after link.config frame)
        (keyAfter link.owner frame) 10 (by rw [link.sizeP];decide)
  have guard := GovernInput.record (e := e) (t := u) (after link.domainImage frame) (keyAfter link.id frame)
    82 0x1b7329923fe7bfa7 link.sizeD (by rw [link.sizeD];decide)
  simp only [next,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff]
  constructor
  · rintro ⟨_,⟨same,rfl⟩,ok⟩
    exact ⟨⟨keyEq.mp same,(guard.mp ok).1⟩,(guard.mp ok).2⟩
  · rintro ⟨⟨same,h⟩,rfl⟩
    exact ⟨_,⟨keyEq.mpr same,rfl⟩,guard.mpr ⟨h,rfl⟩⟩

theorem authority {s : SvmState} {g p d pid : Ptr} {e : Env} {gov cfg dom : Raw}
    (link : Linked s g p d pid e gov cfg dom) :
    Spec s (Govern.authority g p d pid s) 160 (GovernContract.Root e gov cfg dom) := by
  have room := link.room
  have lookup := GovernLookup.protocol link.config (by omega) link.protocol
  have rest (t : SvmState) (ok : protocolKey p pid s = .ok () t) (frame : Frame s t 72) :=
    GovernCheck.before (second link frame)
      (GovernLookup.domain (after link.domainImage frame) (by have := frame.level;omega) (link.domain t ok))
  have all := GovernCheck.before (first link) (combine lookup rest)
  rw [parts]
  apply GovernCheck.change all
  simp only [GovernContract.Root,GovernContract.Record,Header,and_assoc]
  rfl

end Program.GovernRoot
