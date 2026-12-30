import LaneEndFind

namespace Program.LaneEndOwnerRow
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput OwnerScratch
open AccountView (dataPtr keyPtr)
variable {m p b r n q pid bump dest : Ptr} {bytes : Nat} {id : Key}
open LaneEndWitnessHeader
variable {a : Ptr} {row : Raw} {e : FirmRule.Env}

def fields (m r : Ptr) : SolanaM Ptr := do
  requireKeyEq (r+10) (m+10) 6002
  requireKeyEq (r+42) (m+42) 6002
  SolanaM.require ((← loadU8 r 8) == 7 && (← loadU16 r 74) == 0) 6002
  return r

def load (m a pid : Ptr) : SolanaM Ptr := do
  requireWritable a 6028
  let r ← LaneEndResidual.read a pid 100 0x0e0fb2e4ecaecd73
  fields m r

def valid (e : FirmRule.Env) (ma row : Raw) :=
  row.account.writable && !row.executable && FirmWriteRule.record e row 100 residualTag &&
    byte row 8 == 7 && key row 10 == key ma 10 && key row 42 == key ma 42 && Wire.read row.data 74 2 == 0

theorem parts (p n m pid : Ptr) : LaneEndResidual.residual p n m pid = (do
    let dest ← LaneEndFind.find m pid
    let a ← LaneEndResidual.seek p dest n 6002
    load m a pid) := by
  simp only [LaneEndResidual.residual,LaneEndFind.find,load,fields,GovernRole.assoc,CreateInvoke.pureBind]

theorem data (base : BytesAt s m ma.data) (ms : ma.data.length = 1698)
    (im : BytesAt s r row.data) (sz : row.data.length = 100) :
    fields m r s = .ok a t ↔
    key row 10 = key ma 10 ∧ key row 42 = key ma 42 ∧ byte row 8 = 7 ∧
    Wire.read row.data 74 2 = 0 ∧ a = r ∧ t = s := by
  have first : readPubkey s (r+10) = readPubkey s (m+10) ↔ key row 10 = key ma 10 :=
    AccountImage.keyEq (AccountImage.asKey im 10 (by omega)) (AccountImage.asKey base 10 (by omega))
  have second : readPubkey s (r+42) = readPubkey s (m+42) ↔ key row 42 = key ma 42 :=
    AccountImage.keyEq (AccountImage.asKey im 42 (by omega)) (AccountImage.asKey base 42 (by omega))
  have shard : s.readU16 (r+74) = 0 ↔ Wire.read row.data 74 2 = 0 := by
    have value : (s.readU16 (r+74)).toNat = Wire.read row.data 74 2 :=
      OwnerRead.read16 im 74 (by omega)
    rw [← UInt16.toNat_inj,value,UInt16.toNat_zero]
  have tag : s.mem (r+8) = byte row 8 := AccountImage.asByte im 8 (by omega)
  simp [-bind_pure_comp,fields,bind_ok_iff,requireKeyEq_ok_iff,OwnerContext.one,require_ok_iff,
    first,second,shard,tag,and_assoc]

theorem loaded (base : BytesAt s m ma.data) (ms : ma.data.length = 1698)
    (v : View s a row) (program : Address.Stored s pid e.clearing) :
    load m a pid s = .ok r t ↔ valid e ma row = true ∧ r = dataPtr a ∧ t = s := by
  have writable : s.readU8 (a+ABI.accIsWritableOffset) ≠ 0 ↔ row.account.writable = true := by
    rw [← bne_iff_ne,v.writable]
  have head := header (size:=100) (tag:=0x0e0fb2e4ecaecd73) v program (by decide)
  have correct : FirmPermitHeader.Valid row e.clearing 100 0x0e0fb2e4ecaecd73 ↔
      FirmWriteRule.record e row 100 residualTag = true := by
    simp only [FirmPermitHeader.Valid,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq,and_assoc];rfl
  simp only [load,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,writable]
  constructor
  · rintro ⟨_,⟨w,rfl⟩,q,u,rd,yes⟩
    obtain ⟨ok,offline,rfl,rfl⟩ := (head _ _).mp rd
    obtain ⟨domain,owner,tag,shard,rfl,rfl⟩ := (data base ms v.image.bytes ok.2.1).mp yes
    simp [valid,w,offline,correct.mp ok,domain,owner,tag,shard]
  · rintro ⟨ok,rfl,rfl⟩
    simp only [valid,Bool.and_eq_true,Bool.not_eq_true',beq_iff_eq] at ok
    obtain ⟨⟨⟨⟨⟨⟨w,offline⟩,recOk⟩,tag⟩,domain⟩,owner⟩,shard⟩ := ok
    have spec := correct.mpr recOk
    exact ⟨_,⟨w,rfl⟩,_,_,(head _ _).mpr ⟨spec,offline,rfl,rfl⟩,
      (data base ms v.image.bytes spec.2.1).mpr ⟨domain,owner,tag,shard,rfl,rfl⟩⟩

end Program.LaneEndOwnerRow
