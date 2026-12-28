import RegisterShard

namespace Program.RegisterPositionGuard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage GovernInput GovernCheck

def isoSeeds (a m p : Raw) := [Creation.seed "iso",asBytes m.account.key,field a 42 4,field p 42 2]
def position (e : Env) (a m p : Raw) :=
  Governance.record e p (isoSeeds a m p) 157 [103,169,71,192,114,182,83,62] ∧
  key p 10 = m.account.key ∧ byte p 44 = 0 ∧ field p 53 4 = field a 42 4 ∧ Wire.read p.data 57 8 = 0

def eligible (e : Env) (a m p : Raw) :=
  Registry.layoutOK e a ∧ Registry.user e m 0 ∧ key a 10 = key m 10 ∧ position e a m p

def active (l ma ip : Ptr) : SolanaM Unit := do
  requireKeyEq (ip+10) (AccountView.keyPtr ma)
  SolanaM.require ((← loadU8 ip 44) == 0 && (← loadU32 ip 53) == (← loadU32 l 42) &&
    (← loadU64 ip 57) == 0) 6023

theorem market {s : SvmState} {l ip : Ptr} {a p : Raw} (layout : BytesAt s l a.data)
    (isolated : BytesAt s ip p.data) (size : a.data.length = 64) (len : p.data.length = 157) :
    s.readU32 (ip+53) = s.readU32 (l+42) ↔ field p 53 4 = field a 42 4 := by
  obtain ⟨src,ls⟩ := RegisterWrite.slice isolated 53 4 (by omega) (by decide)
  obtain ⟨dst,ld⟩ := RegisterWrite.slice layout 42 4 (by omega) (by decide)
  have x : encode 4 (s.readU32 (ip+53)).toNat = field p 53 4 := CreateGrantStore.load src ls
  have y : encode 4 (s.readU32 (l+42)).toNat = field a 42 4 := CreateGrantStore.load dst ld
  rw [← x,← y]
  exact ⟨fun h => by rw [h],fun h => UInt32.toNat_inj.mp
    (by simpa only [roundTrip 4 _ (s.readU32 (ip+53)).toNat_lt,
      roundTrip 4 _ (s.readU32 (l+42)).toNat_lt] using congrArg decode h)⟩

theorem live {s t : SvmState} {l ma ip : Ptr} {a m p : Raw} (layout : BytesAt s l a.data)
    (isolated : BytesAt s ip p.data) (size : a.data.length = 64) (len : p.data.length = 157)
    (stored : Address.Stored s (AccountView.keyPtr ma) m.account.key) :
    active l ma ip s = .ok () t ↔
    (key p 10 = m.account.key ∧ byte p 44 = 0 ∧ field p 53 4 = field a 42 4 ∧
      Wire.read p.data 57 8 = 0) ∧ t = s := by
  have link : readPubkey s (ip+10) = readPubkey s (AccountView.keyPtr ma) ↔ key p 10 = m.account.key :=
    AccountImage.keyEq (AccountImage.asKey isolated 10 (by omega)) stored.bytes.data
  have openPos : s.mem (ip+44) = byte p 44 := AccountImage.asByte isolated 44 (by omega)
  have flat : s.readU64 (ip+57) = 0 ↔ Wire.read p.data 57 8 = 0 := by
    rw [← UInt64.toNat_inj,UInt64.toNat_zero]
    exact iff_of_eq (congrArg (· = 0) (read64 isolated 57 (by omega)))
  simp [active,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,require_ok_iff,
    link,openPos,flat,market layout isolated size len,and_assoc]

structure Iso (s : SvmState) (l ma ip pid : Ptr) (e : Env) (a m p : Raw) : Prop where
  lay : Image s l a
  margin : Image s ma m
  info : Image s ip p
  id : Address.Stored s pid e.runtime.clearing
  size : a.data.length = 64
  msize : m.data.length = 1698
  len : p.data.length = 157
  room : 120 ≤ s.stackSp.toNat
  lookup : Derives e p (isoSeeds a m p) (RegisterLookup.isoResult s ma l ip pid)

def isolated (l ma ip pid : Ptr) : SolanaM Unit := do
  requireKeyEq (AccountView.dataPtr l+10) (AccountView.dataPtr ma+10)
  Govern.record ip pid 157 0x3e53b672c047a967 6023
  RegisterLookup.isoKey ma l ip pid
  active (AccountView.dataPtr l) ma (AccountView.dataPtr ip)

theorem linked {s : SvmState} {l ma ip pid : Ptr} {e : Env} {a m p : Raw}
    (h : Iso s l ma ip pid e a m p) :
    Spec s (isolated l ma ip pid s) 120 (key a 10 = key m 10 ∧ position e a m p) := by
  have eq (t : SvmState) : requireKeyEq (AccountView.dataPtr l+10) (AccountView.dataPtr ma+10)
      Err.invalidAccountData s = .ok () t ↔ key a 10 = key m 10 ∧ t = s := by
    rw [requireKeyEq_ok_iff]
    exact and_congr (AccountImage.keyEq
      (AccountImage.asKey h.lay.bytes 10 (by rw [h.size];decide))
      (AccountImage.asKey h.margin.bytes 10 (by rw [h.msize];decide))) Iff.rfl
  have first (t : SvmState) := GovernInput.record (e := e) (t := t) h.info h.id 157
    0x3e53b672c047a967 h.len (by rw [h.len];decide) 6023
  have lookup := RegisterLookup.iso (parent := m.account.key) (mid := field a 42 4)
    h.info h.room h.lookup
  have last (t : SvmState) (_ : RegisterLookup.isoKey ma l ip pid s = .ok () t)
      (frame : Frame s t 120) :
      Spec t (active (AccountView.dataPtr l) ma (AccountView.dataPtr ip) t) 0
        (key p 10 = m.account.key ∧ byte p 44 = 0 ∧ field p 53 4 = field a 42 4 ∧
          Wire.read p.data 57 8 = 0) :=
    asSpec fun _ => live (m := m) (after h.lay frame).bytes (after h.info frame).bytes h.size h.len
      (keyAfter h.margin.info.address frame)
  apply GovernCheck.change (before eq (before first (combine lookup last)))
  simp only [position,GovernContract.record_iff,GovernContract.Record,Header,and_assoc]
  rfl

def guards (l ma ip pid : Ptr) : SolanaM Unit := do
  Register.layout l pid
  Register.user ma pid 0 6005
  isolated l ma ip pid

structure View (s : SvmState) (l ma ip pid : Ptr) (e : Env) (a m p : Raw) : Prop where
  layout : RegisterGuard.Layout s l pid e a
  margin : ∀ t, Register.layout l pid s = .ok () t → RegisterGuard.User t ma pid e m
  iso : ∀ t u, Register.layout l pid s = .ok () t → Register.user ma pid 0 6005 t = .ok () u →
    Iso u l ma ip pid e a m p

theorem checked {s : SvmState} {l ma ip pid : Ptr} {e : Env} {a m p : Raw}
    (h : View s l ma ip pid e a m p) :
    Spec s (guards l ma ip pid s) 320 (eligible e a m p) := by
  unfold guards eligible
  apply combine (b := 224) (RegisterGuard.layout h.layout)
  intro t first _
  apply combine (b := 120) (RegisterGuard.user (h.margin t first) 0 6005)
  exact fun u second _ => linked (h.iso t u first second)

end Program.RegisterPositionGuard
