import LaneCashDerive

namespace Program.LaneCashSchema
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput CollectTable CollectView
open AccountView (dataPtr keyPtr)
open Governance (Env)
variable {s t u : SvmState} {ctx q acc pid domain : Ptr} {xs : List Raw} {used : List Key}
  {k dom : Key} {x : Raw} {e : Env}
open LaneCashLookup (select inspect)
open LaneEndCashFind (buf)
open LaneEndFind (answer)

def valid (e : Env) (x : Raw) (dom : Key) :=
  x.account.writable = true ∧ RiskWire.schema e.runtime x 76 LaneEndWire.ledgerTag = true ∧
    key x 10 = dom ∧ Wire.read x.data 42 2 = 0

theorem header (e : Env) (x : Raw) :
    Header e x 76 0x9b8205a5585c3a7f ↔
    RiskWire.schema e.runtime x 76 LaneEndWire.ledgerTag = true := by
  simp only [Header,RiskWire.schema,Bool.and_eq_true,beq_iff_eq,
    show (!x.executable) = true ↔ x.executable = false by cases x.executable <;> decide,
    show (76:Ptr).toNat = 76 by rfl,show encode 8 (0x9b8205a5585c3a7f:Ptr).toNat =
      LaneEndWire.ledgerTag by decide,and_assoc]

theorem size {width tag code : Ptr} (im : Image s acc x) (fit : x.data.length < 2^64)
    (ok : Govern.record acc pid width tag code s = .ok () t) : x.data.length = width.toNat := by
  have len : x.data.length = (UInt64.ofNat x.data.length).toNat :=
    (Nat.mod_eq_of_lt fit).symm
  have word := OwnerAdmission.readLength im.info _ len
  simp only [Govern.record,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireKeyEq_ok_iff,
    Owner.check,require_ok_iff,AccountView.dataLen,loadU64,rawLoadU64,SvmStep.ok.injEq] at ok
  obtain ⟨_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,_,⟨rfl,rfl⟩,_,⟨eq,_⟩,_⟩ := ok
  rw [word,beq_iff_eq] at eq
  exact len.trans (congrArg UInt64.toNat eq)

theorem checked (im : Image s acc x) (fit : x.data.length < 2^64)
    (id : Address.Stored s pid e.runtime.clearing) (stored : Address.Stored s (keyPtr domain) dom)
    (p : Ptr) (t : SvmState) :
    inspect pid domain acc s = .ok p t ↔ valid e x dom ∧ p = dataPtr acc ∧ t = s := by
  have w : (¬s.mem (acc+ABI.accIsWritableOffset) = 0) ↔ x.account.writable = true := im.writable
  by_cases sz : x.data.length = 76
  · have recd := fun u => GovernInput.record (e:=e) (t:=u) im id 76 0x9b8205a5585c3a7f
      sz (by omega) 6013
    have link : readPubkey s (dataPtr acc+10) = readPubkey s (keyPtr domain) ↔ key x 10 = dom :=
      GovernInput.linked im stored 10 (by omega)
    have zero : s.readU16 (dataPtr acc+42) = 0 ↔ Wire.read x.data 42 2 = 0 := by
      rw [← UInt16.toNat_inj,← OwnerRead.read16 im.bytes 42 (by omega)];rfl
    simp [inspect,valid,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,
      requireKeyEq_ok_iff,w,recd,header,link,loadU16,rawLoadU16,and_assoc,-bind_pure_comp,
      require_ok_iff,pure_ok_iff,zero]
  · constructor
    · intro run
      rw [inspect,bind_ok_iff,OwnerContext.one] at run
      obtain ⟨u,first,rest⟩ := run
      obtain ⟨_,rfl⟩ := (requireWritable_ok_iff ..).mp first
      rw [bind_ok_iff,OwnerContext.one] at rest
      obtain ⟨y,record,_⟩ := rest
      exact False.elim (sz (size im fit record))
    · rintro ⟨⟨_,schema,_⟩,_⟩
      exact False.elim (sz ((header e x).mpr schema).2.2.1)

end Program.LaneCashSchema
