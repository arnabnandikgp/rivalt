import ObserveProof
import CreateLayoutGuard
import GovernRisk

namespace Program.ObserveMarket
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

/-! Observation instructions read the market and state without requiring
them writable. They use separate frames for the two lookups. -/

def stateArgs (s : SvmState) (m p : Ptr) : SvmState :=
  let buf := s.stackSp-88
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+48) 0x65746174736d
  let t := pair t buf 0 (buf+48) 6
  let t := pair t buf 16 (AccountView.dataPtr m+42) 4
  pair t buf 32 (AccountView.dataPtr p+9) 1

def stateKey (m p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU64 buf 48 0x65746174736d
  Owner.seed buf 0 (buf+48) 6
  Owner.seed buf 16 (AccountView.dataPtr m+42) 4
  Owner.seed buf 32 (AccountView.dataPtr p+9) 1
  Govern.checkAddress p pid buf 3 (buf+56)

def stateResult (s : SvmState) (m p pid : Ptr) :=
  target (stateArgs s m p) (s.stackSp-88) 3 pid 56

theorem state {s : SvmState} {p pid : Ptr} {a : Raw} (m : Ptr) (terms : Raw) {e : Env}
    (im : Image s p a) (space : 88 ≤ s.stackSp.toNat)
    (bind : Derives e a [[109,115,116,97,116,101],field terms 42 4]
      (stateResult s m p pid)) :
    Spec s (stateKey m p pid s) 88
      (e.derive [[109,115,116,97,116,101],field terms 42 4] =
        some (a.account.key,byte a 9)) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 48 0x65746174736d (by change buf.toNat+48+8 ≤ _;omega)
  have f0 := writePair name 0 (buf+48) 6 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (AccountView.dataPtr m+42) 4 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (AccountView.dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have quiet : traceOf (stateArgs s m p) = traceOf s := by
    simp only [stateArgs,pairTrace,wordTrace]
    rfl
  exact address (count := 3) (pid := pid) (off := 56) im f2
    (by change buf.toNat+56+32 ≤ _;omega) top quiet bind

structure View (s : SvmState) (d m st pid : Ptr) (e : Env) (dom terms info : Raw) : Prop where
  market : CreateLayoutGuard.Market s m pid e terms
  domain : Address.Stored s (AccountView.keyPtr d) dom.account.key
  status : Image s st info
  size : info.data.length = 51
  room : 176 ≤ s.stackSp.toNat
  lookup : ∀ t, Create.marketRecord m pid s = .ok () t →
    Derives e info [[109,115,116,97,116,101],field terms 42 4] (stateResult t m st pid)

def readPair (d m st pid code : Ptr) : SolanaM Unit := do
  requireKeyEq (AccountView.dataPtr m+10) (AccountView.keyPtr d)
  Govern.record st pid 51 0xc2a4605fd77b7d00 code
  requireKeyEq (AccountView.dataPtr st+10) (AccountView.keyPtr m)

theorem parts (d m st pid code : Ptr) :
    Observe.market d m st pid code = (do
      Create.marketRecord m pid
      readPair d m st pid code
      stateKey m st pid : SolanaM Unit) := by
  simp only [readPair,GovernRole.assoc]
  rfl

theorem checked {s : SvmState} {d m st pid : Ptr} {e : Env} {dom terms info : Raw}
    (h : View s d m st pid e dom terms info) (code : Ptr) :
    Spec s (Observe.market d m st pid code s) 176
      (Governance.market e dom terms ∧ Governance.state e terms info) := by
  have guard (t : SvmState) (ok : Create.marketRecord m pid s = .ok () t) (frame : Frame s t 88) :
      Spec t ((readPair d m st pid code >>= fun _ => stateKey m st pid) t) 88
        (key terms 10 = dom.account.key ∧ Governance.state e terms info) := by
    have a := after h.market.info frame
    have i := after h.status frame
    have x := GovernInput.linked a (keyAfter h.domain frame) 10 (by rw [h.market.size];decide)
    have y := GovernInput.linked i a.info.address 10 (by rw [h.size];decide)
    have id := keyAfter h.market.id frame
    have cfg (u : SvmState) := GovernInput.record (e := e) (t := u) i id 51
      0xc2a4605fd77b7d00 h.size (by rw [h.size];decide) code
    have front (u : SvmState) : readPair d m st pid code t = .ok () u ↔
        (key terms 10 = dom.account.key ∧ Header e info 51 0xc2a4605fd77b7d00 ∧
         key info 10 = terms.account.key) ∧ u = t := by
      simp only [readPair,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff]
      constructor
      · rintro ⟨_,⟨pre,rfl⟩,v,step,last⟩
        obtain ⟨head,rfl⟩ := (cfg v).mp step
        exact ⟨⟨x.mp pre,head,y.mp last.1⟩,last.2⟩
      · rintro ⟨⟨pre,head,last⟩,rfl⟩
        exact ⟨_,⟨x.mpr pre,rfl⟩,_,(cfg _).mpr ⟨head,rfl⟩,y.mpr last,rfl⟩
    have room := h.room
    have lev := frame.level
    have addr := state m terms i (by omega) (h.lookup t ok)
    apply GovernCheck.change (before front addr)
    simp only [Header,Governance.state,Bool.and_eq_true,beq_iff_eq,GovernContract.record_iff,
      GovernContract.Record,and_assoc]
    constructor
    · rintro ⟨x,p,ex,n,tag,v,k,f⟩
      exact ⟨x,p,ex,n,tag,v,f,k⟩
    · rintro ⟨x,p,ex,n,tag,v,f,k⟩
      exact ⟨x,p,ex,n,tag,v,k,f⟩
  rw [parts]
  apply GovernCheck.change (combine (CreateLayoutGuard.listed h.market) guard)
  simp only [Governance.market,Bool.and_eq_true,beq_iff_eq,and_assoc]
  rfl

end Program.ObserveMarket
