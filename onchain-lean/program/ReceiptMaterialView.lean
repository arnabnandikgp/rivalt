import ReceiptMaterialData
import LaneEndFind

namespace Program.ReceiptMaterialView
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptMaterialData (Data Width)
open GovernInput (Frame)
open GovernCheck (Spec combine asSpec)

open LaneEndWitnessHeader (View)
open StartInput (Input)
open ReceiptMaterialInput (separate count)
open BankTable (descriptor record)

structure Views (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  pid : Address.Stored s q.pid rt.env.program
  view : b.extra = true → ∀ (k : Nat) (t : SvmState), Frame s t k → View t q.res b.res.raw

theorem Views.later {k : Nat} (h : Views s q rt b) (fr : Frame s t k) : Views t q rt b :=
  ⟨GovernInput.keyAfter h.pid fr,fun yes n u fu =>
    h.view yes (k+n) u (GovernInput.compose fr fu)⟩

theorem views (h : Input s p len xs rt b.list) (diff : distinct b = true) :
    Views s (slots p len xs) rt b := by
  refine ⟨(ReceiptMaterialInput.images h diff).program,?_⟩
  intro ex k t fr
  have lt : 8 < b.size := by simp [Bundle.size,ex]
  have wide : 8 < xs.length := by rw [count h];exact lt
  have ok := (separate h).mp diff 8 lt
  have eq : b.list[8]? = some b.res := by simp [Bundle.list,ex]
  have src := h.original 8 wide ok
  have same : b.res.raw = record s p xs 8 := by
    rw [Option.some.inj (eq.symm.trans src)]
  rw [same]
  exact LaneEndWitnessHeader.account h.bank fr wide ok

def fields (m a : Ptr) : SolanaM Unit := do
  requireKeyEq (a+10) (m+10) 6002
  requireKeyEq (a+42) (m+42) 6002
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU16 a 74) == 0) 6002

def access (q : Slots) : SolanaM Unit := do
  requireWritable q.res 6028
  let a ← LaneEndResidual.read q.res q.pid 100 0x0e0fb2e4ecaecd73
  fields (dataPtr q.ma) a

theorem data (h : Data s q msg b) (w : Width b)
    (ex : b.extra = true) (sz : b.res.raw.data.length = 100) :
    fields (dataPtr q.ma) (dataPtr q.res) s = .ok () t ↔
      key b.res.raw 10 = key b.ma.raw 10 ∧ key b.res.raw 42 = key b.ma.raw 42 ∧
      AdlPermitRule.current b.res ∧ Wire.read b.res.raw.data 74 2 = 0 ∧ t = s := by
  let a := dataPtr q.res
  let m := dataPtr q.ma
  have im := (h.res ex).bytes
  have ms := w.ma
  have first : readPubkey s (a+10) = readPubkey s (m+10) ↔ key b.res.raw 10 = key b.ma.raw 10 :=
    AccountImage.keyEq (AccountImage.asKey im 10 (by omega)) (AccountImage.asKey h.ma.bytes 10 (by omega))
  have second : readPubkey s (a+42) = readPubkey s (m+42) ↔ key b.res.raw 42 = key b.ma.raw 42 :=
    AccountImage.keyEq (AccountImage.asKey im 42 (by omega)) (AccountImage.asKey h.ma.bytes 42 (by omega))
  have shard : s.readU16 (a+74) = 0 ↔ Wire.read b.res.raw.data 74 2 = 0 := by
    have value : (s.readU16 (a+74)).toNat = Wire.read b.res.raw.data 74 2 :=
      OwnerRead.read16 im 74 (by omega)
    rw [← UInt16.toNat_inj,value,UInt16.toNat_zero]
  have tag : s.mem (a+8) = byte b.res.raw 8 := AccountImage.asByte im 8 (by omega)
  change fields m a s = .ok () t ↔ _
  simp [fields,bind_ok_iff,requireKeyEq_ok_iff,OwnerContext.one,require_ok_iff,
    first,second,shard,tag,AdlPermitRule.current,and_assoc]
  <;> grind

theorem accessed (h : Data s q msg b) (w : Width b)
    (id : Address.Stored s q.pid rt.env.program) (ex : b.extra = true)
    (v : View s q.res b.res.raw) :
    access q s = .ok () t ↔ balance rt b ∧ t = s := by
  have writable : s.readU8 (q.res+ABI.accIsWritableOffset) ≠ 0 ↔ b.res.raw.account.writable = true := by
    rw [← bne_iff_ne,v.writable]
  have head := LaneEndWitnessHeader.header (size:=100) (tag:=0x0e0fb2e4ecaecd73) v id (by decide)
  simp only [access,bind_ok_iff,OwnerContext.one,requireWritable_ok_iff,writable]
  constructor
  · rintro ⟨_,⟨wr,rfl⟩,a,u,rd,yes⟩
    obtain ⟨ok,offline,rfl,rfl⟩ := (head _ _).mp rd
    obtain ⟨domain,owner,tag,shard,rfl⟩ := (data h w ex ok.2.1).mp yes
    exact ⟨⟨wr,ok,offline,domain,owner,tag,shard⟩,rfl⟩
  · rintro ⟨⟨wr,ok,offline,domain,owner,tag,shard⟩,rfl⟩
    exact ⟨_,⟨wr,rfl⟩,_,_,(head _ _).mpr ⟨ok,offline,rfl,rfl⟩,
      (data h w ex ok.2.1).mpr ⟨domain,owner,tag,shard,rfl⟩⟩

end Program.ReceiptMaterialView
