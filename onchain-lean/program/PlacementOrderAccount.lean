import PlacementRawEntry
import LaneEndWitnessHeader

namespace Program.PlacementOrderAccount
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open LaneEndWitnessHeader (View)
variable {s t : SvmState} {p pid : Ptr} {k : Key} {row : Raw} {b : Bool}

def length (packed : Bool) : Ptr := if packed then 6349 else 390

def Valid (row : Raw) (program : Key) (packed : Bool) :=
  row.account.writable = true ∧ row.account.program = program ∧
    row.executable = false ∧ row.data.length = (length packed).toNat

theorem checked (v : View s p row) (id : Address.Stored s pid k) :
    PlacementAddresses.destination p pid b s = .ok () t ↔ Valid row k b ∧ t = s := by
  have im := v.image
  have fit := im.fit
  have len : row.data.length = (UInt64.ofNat row.data.length).toNat := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt fit]
  have width : UInt64.ofNat row.data.length = (if b then 6349 else 390) ↔
      row.data.length = (length b).toNat := by
    rw [← UInt64.toNat_inj,← len]
    rfl
  have exec : AccountView.isExecutable p s = .ok row.executable s := by
    rw [← v.exec];rfl
  have w : (¬s.mem (p+ABI.accIsWritableOffset) = 0) ↔ row.account.writable = true := by
    rw [← v.writable,bne_iff_ne]
    rfl
  by_cases same : t = s
  · subst t
    simp [PlacementAddresses.destination,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireWritable_ok_iff,requireKeyEq_ok_iff,require_ok_iff,AccountView.dataLen,im.info.marker,w,
    AccountImage.keyEq im.info.program.bytes.data id.bytes.data,
    OwnerAdmission.readLength im.info _ len,width,exec,Valid,and_assoc]
  · simp [PlacementAddresses.destination,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
      requireWritable_ok_iff,requireKeyEq_ok_iff,require_ok_iff,AccountView.dataLen,exec,same,Ne.symm same,and_assoc]

theorem quiet (p pid : Ptr) (b : Bool) : BankTrace.Silent (PlacementAddresses.destination p pid b) := by
  unfold PlacementAddresses.destination
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankTrace.require _ _

end Program.PlacementOrderAccount
