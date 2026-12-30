import LaneEndDomain

namespace Program.LaneEndCashRow
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts GovernInput OwnerScratch
open AccountView (dataPtr keyPtr)
variable {m p b r n q pid bump dest : Ptr} {bytes : Nat} {id : Key}
open LaneEndWitnessHeader
variable {a : Ptr} {row : Raw} {e : FirmRule.Env}

def fields (m r : Ptr) : SolanaM Ptr := do
  requireKeyEq (r+10) (m+10) 6004
  SolanaM.require ((← loadU8 r 8) == 7 && (← loadU16 r 42) == 0) 6004
  return r

def load (m a pid : Ptr) : SolanaM Ptr := do
  requireWritable a 6028
  let r ← LaneEndResidual.read a pid 76 0x9b8205a5585c3a7f
  fields m r

def valid (e : FirmRule.Env) (ma row : Raw) :=
  row.account.writable && !row.executable && FirmWriteRule.record e row 76 ledgerTag &&
    byte row 8 == 7 && key row 10 == key ma 10 && Wire.read row.data 42 2 == 0

theorem data (base : BytesAt s m ma.data) (ms : ma.data.length = 1698)
    (im : BytesAt s r row.data) (sz : row.data.length = 76) :
    fields m r s = .ok a t ↔
    key row 10 = key ma 10 ∧ byte row 8 = 7 ∧
    Wire.read row.data 42 2 = 0 ∧ a = r ∧ t = s := by
  have first : readPubkey s (r+10) = readPubkey s (m+10) ↔ key row 10 = key ma 10 :=
    AccountImage.keyEq (AccountImage.asKey im 10 (by omega)) (AccountImage.asKey base 10 (by omega))
  have shard : s.readU16 (r+42) = 0 ↔ Wire.read row.data 42 2 = 0 := by
    have value : (s.readU16 (r+42)).toNat = Wire.read row.data 42 2 :=
      OwnerRead.read16 im 42 (by omega)
    rw [← UInt16.toNat_inj,value,UInt16.toNat_zero]
  have tag : s.mem (r+8) = byte row 8 := AccountImage.asByte im 8 (by omega)
  simp [-bind_pure_comp,fields,bind_ok_iff,requireKeyEq_ok_iff,OwnerContext.one,require_ok_iff,
    first,shard,tag,and_assoc]

theorem loaded (base : BytesAt s m ma.data) (ms : ma.data.length = 1698)
    (v : View s a row) (program : Address.Stored s pid e.clearing) :
    load m a pid s = .ok r t ↔ valid e ma row = true ∧ r = dataPtr a ∧ t = s := by
  have writable : s.readU8 (a+ABI.accIsWritableOffset) ≠ 0 ↔ row.account.writable = true := by
    rw [← bne_iff_ne,v.writable]
  have head := header (size:=76) (tag:=0x9b8205a5585c3a7f) v program (by decide)
  have correct : FirmPermitHeader.Valid row e.clearing 76 0x9b8205a5585c3a7f ↔
      FirmWriteRule.record e row 76 ledgerTag = true := by
    simp only [FirmPermitHeader.Valid,FirmWriteRule.record,Bool.and_eq_true,beq_iff_eq,and_assoc];rfl
  simp only [load,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,writable]
  constructor
  · rintro ⟨_,⟨w,rfl⟩,q,u,rd,yes⟩
    obtain ⟨ok,offline,rfl,rfl⟩ := (head _ _).mp rd
    obtain ⟨domain,tag,shard,rfl,rfl⟩ := (data base ms v.image.bytes ok.2.1).mp yes
    simp [valid,w,offline,correct.mp ok,domain,tag,shard]
  · rintro ⟨ok,rfl,rfl⟩
    simp only [valid,Bool.and_eq_true,Bool.not_eq_true',beq_iff_eq] at ok
    obtain ⟨⟨⟨⟨⟨w,offline⟩,recOk⟩,tag⟩,domain⟩,shard⟩ := ok
    have spec := correct.mpr recOk
    exact ⟨_,⟨w,rfl⟩,_,_,(head _ _).mpr ⟨spec,offline,rfl,rfl⟩,
      (data base ms v.image.bytes spec.2.1).mpr ⟨domain,tag,shard,rfl,rfl⟩⟩

open BankActiveProbe (ReadOnly)
open LaneEndReads (sameKey writable)
theorem checkFields (m r : Ptr) : ReadOnly (fields m r) := by
  unfold LaneEndCashRow.fields
  repeat' first
    | exact sameKey _ _ _
    | exact BankActiveProbe.check _ _
    | (refine BankActiveProbe.bind ?_ ?_)
    | (intro s;rfl)
    | intro _

theorem loadRow (m a pid : Ptr) : ReadOnly (load m a pid) := by
  unfold load
  exact BankActiveProbe.bind (writable a 6028) fun _ =>
    BankActiveProbe.bind (LaneEndReads.header _ _ _ _) fun _ => checkFields _ _

theorem refused {a : Ptr} {row : Raw} {e : FirmRule.Env}
    (base : BytesAt s m ma.data) (ms : ma.data.length = 1698)
    (v : LaneEndWitnessHeader.View s a row) (program : Address.Stored s pid e.clearing)
    (no : valid e ma row = false) :
    ∃ code, load m a pid s = .err code s := by
  have undo := loadRow m a pid s
  cases step : load m a pid s with
  | ok out post =>
    have yes := (loaded base ms v program).mp step
    rw [no] at yes
    cases yes.1
  | err code post =>
    rw [step] at undo
    exact ⟨code,by rw [show post = s from undo]⟩


theorem parts (p n m pid : Ptr) :
    LaneEndResidual.ledger p n m pid = (do
      let dom ← LaneEndResidual.seek p (m+10) n 6002
      let d ← LaneEndResidual.read dom pid 82 0x1b7329923fe7bfa7
      let name ← LaneEndDomain.derive m d pid
      let a ← LaneEndResidual.seek p name n 6013
      load m a pid) := by
  simp only [LaneEndResidual.ledger,load,LaneEndCashRow.fields,LaneEndDomain.derive,
    LaneEndCashFind.domainKey,LaneEndDomain.verify,LaneEndCashFind.cashKey,GovernRole.assoc,
    CreateInvoke.pureBind]

end Program.LaneEndCashRow
