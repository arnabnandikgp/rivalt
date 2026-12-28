import RegisterLookup
import CreateLayoutGuard

namespace Program.RegisterGuard
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance GovernInput GovernCheck OwnerImage RegisterLookup

/-! Registry checks authenticate existing records against the host
rules. They leave caller account memory and the event stream intact. -/

structure User (s : SvmState) (p pid : Ptr) (e : Env) (m : Raw) : Prop where
  info : Image s p m
  id : Address.Stored s pid e.runtime.clearing
  size : m.data.length = 1698
  room : 104 ≤ s.stackSp.toNat
  address : Derives e m [Creation.seed "margin",field m 42 32,field m 74 4] (userResult s p pid)

def live (a : Ptr) (mode : UInt8) (fault : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 a 82) == 0 && (← loadU8 a 78) == mode) fault
  Owner.check ((← loadU32 a 150) <= 16)

theorem admissible {s t : SvmState} {p : Ptr} {m : Raw} (h : BytesAt s p m.data)
    (size : m.data.length = 1698) (mode : UInt8) (fault : Ptr) :
    live p mode fault s = .ok () t ↔
      (byte m 82 = 0 ∧ byte m 78 = mode ∧ Wire.read m.data 150 4 ≤ 16) ∧ t = s := by
  have a : s.mem (p+82) = byte m 82 := AccountImage.asByte h 82 (by omega)
  have b : s.mem (p+78) = byte m 78 := AccountImage.asByte h 78 (by omega)
  have n : (s.readU32 (p+150)).toNat = Wire.read m.data 150 4 := read32 h 150 (by omega)
  have cap : s.readU32 (p+150) ≤ 16 ↔ Wire.read m.data 150 4 ≤ 16 := by
    rw [UInt32.le_iff_toNat_le,n];rfl
  simp [live,Owner.check,bind_ok_iff,require_ok_iff,a,b,cap,and_assoc]

theorem user {s : SvmState} {p pid : Ptr} {e : Env} {m : Raw} (h : User s p pid e m)
    (mode : UInt8) (fault : Ptr) :
    Spec s (Register.user p pid mode fault s) 104 (Registry.user e m mode) := by
  have first (t : SvmState) := GovernInput.record (e := e) (t := t) h.info h.id 1698
    0x30a1c450c38e1198 h.size (by rw [h.size];decide) fault
  have lookup := RegisterLookup.user h.info h.room h.address
  have last (t : SvmState) (_ : userKey p pid s = .ok () t) (frame : Frame s t 104) :
      Spec t (live (AccountView.dataPtr p) mode fault t) 0
        (byte m 82 = 0 ∧ byte m 78 = mode ∧ Wire.read m.data 150 4 ≤ 16) :=
    asSpec fun _ => admissible (after h.info frame).bytes h.size mode fault
  have parts : Register.user p pid mode fault =
      (Govern.record p pid 1698 0x30a1c450c38e1198 fault >>= fun _ =>
       userKey p pid >>= fun _ => live (AccountView.dataPtr p) mode fault) := by
    simp only [userKey,GovernRole.assoc]
    rfl
  rw [parts]
  apply GovernCheck.change (before first (combine lookup last))
  simp only [Registry.user,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,
    GovernContract.record_iff,GovernContract.Record,Header,and_assoc]
  rfl

structure Layout (s : SvmState) (p pid : Ptr) (e : Env) (m : Raw) : Prop where
  info : Image s p m
  id : Address.Stored s pid e.runtime.clearing
  size : m.data.length = 64
  room : 96 ≤ s.stackSp.toNat
  address : Derives e m [Creation.seed "risk_layout",field m 42 4] (layoutResult s p pid)

theorem layout {s : SvmState} {p pid : Ptr} {e : Env} {m : Raw} (h : Layout s p pid e m) :
    Spec s (Register.layout p pid s) 96 (Registry.layoutOK e m) := by
  have first (t : SvmState) := GovernInput.record (e := e) (t := t) h.info h.id 64
    0xd6f0d82b7c842afb h.size (by rw [h.size];decide) 6021
  have lookup := RegisterLookup.layout h.info h.room h.address
  have parts : Register.layout p pid =
      (Govern.record p pid 64 0xd6f0d82b7c842afb 6021 >>= fun _ => layoutKey p pid) := rfl
  rw [parts]
  apply GovernCheck.change (before first lookup)
  simp only [Registry.layoutOK,GovernContract.record_iff,GovernContract.Record,Header,and_assoc]
  rfl

structure Directory (s : SvmState) (p pid : Ptr) (e : Env) (m : Raw) : Prop where
  info : Image s p m
  id : Address.Stored s pid e.runtime.clearing
  size : m.data.length = 34
  room : 168 ≤ s.stackSp.toNat
  address : Derives e m [Creation.seed "rdir",field m 10 4,[byte m 14],field m 15 2,
    [byte m 17],field m 18 8] (directoryResult s p pid)

theorem directory {s : SvmState} {p pid : Ptr} {e : Env} {m : Raw} (h : Directory s p pid e m) :
    Spec s (Register.directory p pid s) 168 (Registry.directory e m) := by
  have first (t : SvmState) := GovernInput.record (e := e) (t := t) h.info h.id 34
    0x8c8c9b403a5a808b h.size (by rw [h.size];decide) 6021
  have lookup := RegisterLookup.directory h.info h.room h.address
  have wr (t : SvmState) : requireWritable p Err.invalidAccountData s = .ok () t ↔ m.account.writable ∧ t = s := by
    rw [requireWritable_ok_iff,h.info.writable]
  have parts : Register.directory p pid =
      (Govern.record p pid 34 0x8c8c9b403a5a808b 6021 >>= fun _ =>
        requireWritable p >>= fun _ => directoryKey p pid) := by
    simp only [Register.directory,directoryKey,Register.directorySeeds,GovernRole.assoc]
  rw [parts]
  apply GovernCheck.change (before first (before wr lookup))
  simp only [Registry.directory,Bool.and_eq_true,GovernContract.record_iff,
    GovernContract.Record,Header,and_assoc]
  constructor
  · rintro ⟨owner,exec,len,tag,ver,wr,key⟩
    exact ⟨wr,owner,exec,len,tag,ver,key⟩
  · rintro ⟨wr,owner,exec,len,tag,ver,key⟩
    exact ⟨owner,exec,len,tag,ver,wr,key⟩

end Program.RegisterGuard
