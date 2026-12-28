import CashPacket

namespace Program.CashCall
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CpiInvokeAuto CashPacket

/-! Compare the runtime's decoded call with the independent request.
The balance response is a separate contract. -/
def Matches (c : CpiCall) (q : Call) :=
  c.program = encode 32 q.program.toNat ∧
  c.accounts = [(encode 32 q.source.toNat,true,false),(encode 32 q.mint.toNat,false,false),
    (encode 32 q.destination.toNat,true,false),(encode 32 q.authority.toNat,false,true)] ∧
  c.data = transferData q

structure Addresses (s : SvmState) (a : Views) (q : Call) : Prop where
  token : Address.Stored s (AccountView.keyPtr a.token) q.program
  source : Address.Stored s (AccountView.keyPtr a.src) q.source
  mint : Address.Stored s (AccountView.keyPtr a.mint) q.mint
  dest : Address.Stored s (AccountView.keyPtr a.dst) q.destination
  owner : Address.Stored s (AccountView.keyPtr a.signer) q.authority
  decimals : q.decimals = 6

theorem readSpan {s : SvmState} {j : Ptr} {bs : Bytes} (im : Output.Span s j bs) :
    memReadBytes s.mem j bs.length = bs := by
  induction bs generalizing j with
  | nil => rfl
  | cons x xs ih =>
    have first : s.mem j = x := by
      have h := im 0 (by simp)
      rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at h
      exact h
    simp only [List.length_cons,memReadBytes,first]
    congr 1
    apply ih
    intro i hi
    have h := im (i+1) (by simp [hi])
    rw [UInt64.ofNat_add,UInt64.add_comm (UInt64.ofNat i),← UInt64.add_assoc] at h
    exact h

variable {s u t : SvmState} {a : Views} {q : Call} {n b g k : Ptr}

theorem readKey {j : Ptr} {key : Key} (im : Address.Stored s j key) :
    memReadBytes s.mem j 32 = encode 32 key.toNat := by
  have h := readSpan (s := s) (j := j) (bs := encode 32 key.toNat) im.bytes.data
  rw [width] at h
  exact h

theorem decoded (packet : Packet s u a n g k b) (keys : Addresses s a q) (eq : q.amount = n)
    (post : SvmState) :
    Matches (cpiCallOf u.mem post.mem ((layout a b g k).call.inv u)) q := by
  have h := packet.record
  have lift {j : Ptr} {x : Key} (y : Address.Stored s j x) :
      memReadBytes u.mem j 32 = encode 32 x.toNat := by
    have sz := packet.size
    have sp := packet.frame.sp
    apply readKey
    exact ⟨by rw [sp];have := y.above;omega,
      FundEvent.move y.bytes (fun z lo _ => h.above z (Nat.le_trans y.above lo))⟩
  refine ⟨?_,?_,?_⟩
  · change memReadBytes u.mem _ 32 = _
    rw [h.programPtr,lift keys.token]
  · simp only [cpiCallOf,h.metas,entries,expectedCpiMetasList,expectedCpiMeta,List.map,
      lift keys.source,lift keys.mint,lift keys.dest,lift keys.owner]
    rfl
  · have r := readSpan (s := u) (j := b+328) (bs := data n) packet.bytes
    rw [show (data n).length = 10 by simp [data,width]] at r
    simp only [cpiCallOf,h.dataPtr,h.dataLen,transferData,eq,keys.decimals]
    exact r

theorem syscall (ok : invoke b g k u = .ok () t) :
    sysInvokeSignedC b (b+104) 4 g k u = .ok 0 t := by
  simp only [invoke,bind_ok_iff,require_ok_iff,beq_iff_eq] at ok
  obtain ⟨_,_,call,rfl,rfl⟩ := ok
  exact call

theorem trace (a : Views) (ok : invoke b g k u = .ok () t) :
    let inv := (layout a b g k).call.inv u
    t.cpiCalls = u.cpiCalls ++ [cpiCallOf u.mem t.mem inv] ∧
    t.cpiTrace = u.cpiTrace ++ [inv] ∧ t.logs = u.logs ∧ t.stackSp = u.stackSp ∧
    t.slot = u.slot := by
  have step := syscall ok
  unfold sysInvokeSignedC at step
  split at step
  · cases step
  dsimp only at step
  repeat' first | split at step | cases step
  all_goals exact ⟨rfl,rfl,rfl,rfl,rfl⟩

end Program.CashCall
