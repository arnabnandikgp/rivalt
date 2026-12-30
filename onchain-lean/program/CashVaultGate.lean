import CashVaultBuffer

namespace Program.CashVaultGate
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashVaultBuffer

def Keys (r : Runtime) (d m a v : Raw) :=
  r.derive (.vaultAuth (CashPrincipal.id d) 0) (byte d 77) = some a.account.key ∧
  r.derive (.vault (CashPrincipal.id d) 0 m.account.key) (byte d 76) = some v.account.key

structure Answers (s : SvmState) (ap mp pid dp : Ptr) (r : Runtime) (d m : Raw) : Prop where
  authority : r.derive (.vaultAuth (CashPrincipal.id d) 0) (byte d 77) =
    target (args s dp) (buf s) 4 pid 96
  vault : ∀ t, first s ap pid dp = .ok () t →
    r.derive (.vault (CashPrincipal.id d) 0 m.account.key) (byte d 76) =
      target (more t (buf s) mp dp) (buf s) 5 pid 96

def inspect (ap vp mp dp : Ptr) : SolanaM Unit := do
  requireNonDup ap
  requireKeyEq (dp+12) (AccountView.keyPtr mp)
  requireKeyEq (dp+44) (AccountView.keyPtr vp)

def Allowed (r : Runtime) (d m a v : Raw) :=
  (key d 12 = m.account.key ∧ key d 44 = v.account.key) ∧ Keys r d m a v

variable {s : SvmState} {ap vp mp pid dp : Ptr} {r : Runtime} {d m a v : Raw}

theorem lookupStep (ak : Address.Stored s (AccountView.keyPtr ap) a.account.key)
    (vk : Address.Stored s (AccountView.keyPtr vp) v.account.key)
    (room : 128 ≤ s.stackSp.toNat) (answers : Answers s ap mp pid dp r d m) :
    Spec s (verify ap vp mp pid dp s) 128 (Keys r d m a v) := by
  obtain ⟨pos,pre,silent⟩ := init room dp
  have fit : (buf s).toNat+(96:Ptr).toNat+32 ≤ s.stackSp.toNat := by
    change (buf s).toNat+96+32 ≤ _;omega
  have firstOk : (∃ t, first s ap pid dp = .ok () t) ↔
      r.derive (.vaultAuth (CashPrincipal.id d) 0) (byte d 77) = some a.account.key := by
    rw [answers.authority]
    exact Address.check pre 4 pid 96 _ _ ak fit
  have middle (t : SvmState) (op : first s ap pid dp = .ok () t) :
      Below s (more t (buf s) mp dp) (buf s) ∧ traceOf (more t (buf s) mp dp) = traceOf s := by
    obtain ⟨fr,tr⟩ := kept (p := ap) (pid := pid) (n := 4) pre fit silent op
    exact reuse pos fr tr mp dp
  have lastOk (t : SvmState) (op : first s ap pid dp = .ok () t) :
      (∃ u, last s t vp mp pid dp = .ok () u) ↔
      r.derive (.vault (CashPrincipal.id d) 0 m.account.key) (byte d 76) = some v.account.key := by
    rw [answers.vault t op]
    exact Address.check (middle t op).1 5 pid 96 _ _ vk fit
  constructor
  · constructor
    · rintro ⟨u,h⟩
      obtain ⟨t,op,done⟩ := (steps ..).mp h
      exact ⟨firstOk.mp ⟨t,op⟩,(lastOk t op).mp ⟨u,done⟩⟩
    · rintro ⟨yes,ok⟩
      obtain ⟨t,op⟩ := firstOk.mpr yes
      obtain ⟨u,done⟩ := (lastOk t op).mpr ok
      exact ⟨u,(steps ..).mpr ⟨t,op,done⟩⟩
  · intro u h
    obtain ⟨t,op,done⟩ := (steps ..).mp h
    obtain ⟨mid,q⟩ := middle t op
    obtain ⟨fr,tr⟩ := kept (p := vp) (pid := pid) (n := 5) mid fit q done
    exact ⟨by rw [fr.sp];exact pos,fr.keep,tr⟩

theorem checked (dom : Image s dp d) (size : d.data.length = 82)
    (marker : s.mem ap = ABI.nonDupMarker)
    (ak : Address.Stored s (AccountView.keyPtr ap) a.account.key)
    (vk : Address.Stored s (AccountView.keyPtr vp) v.account.key)
    (mk : Address.Stored s (AccountView.keyPtr mp) m.account.key)
    (room : 128 ≤ s.stackSp.toNat)
    (answers : Answers s ap mp pid (AccountView.dataPtr dp) r d m) :
    Spec s (Cash.vaultKeys ap vp mp pid (AccountView.dataPtr dp) s) 128 (Allowed r d m a v) := by
  have a1 : readPubkey s (AccountView.dataPtr dp+12) = readPubkey s (AccountView.keyPtr mp) ↔
      key d 12 = m.account.key := linked dom mk 12 (by omega)
  have a2 : readPubkey s (AccountView.dataPtr dp+44) = readPubkey s (AccountView.keyPtr vp) ↔
      key d 44 = v.account.key := linked dom vk 44 (by omega)
  have pre (u : SvmState) : inspect ap vp mp (AccountView.dataPtr dp) s = .ok () u ↔
      (key d 12 = m.account.key ∧ key d 44 = v.account.key) ∧ u = s := by
    simp [inspect,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,marker,requireKeyEq_ok_iff,
      a1,and_assoc]
    grind
  have parts : Cash.vaultKeys ap vp mp pid (AccountView.dataPtr dp) = (do
      inspect ap vp mp (AccountView.dataPtr dp)
      verify ap vp mp pid (AccountView.dataPtr dp)) := by
    simp only [inspect,verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact before pre (lookupStep (a := a) (v := v) ak vk room answers)

end Program.CashVaultGate
