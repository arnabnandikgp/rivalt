import ReceiptFinalData
import ReceiptFinalSeeds

namespace Program.ReceiptFinalAddress
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule (Bundle)
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open Governance (field)
open AdlPermitRule (linked current)
open ReceiptFinalData (Data Width)
open ReceiptFinalSeeds
open GovernCheck (Spec combine asSpec)

def receiptField (r : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 (dataPtr r) 8) == 7) 6004

def progressField (r g : Ptr) : SolanaM Unit := do
  requireKeyEq (dataPtr g+10) (keyPtr r) 2001
  SolanaM.require ((← loadU8 (dataPtr g) 8) == 7) 6004

variable {r g d m : Row} {a j v0 k : Ptr}

theorem receiptTest (im : BytesAt s (dataPtr a) r.raw.data) (sz : 370 ≤ r.raw.data.length) :
    receiptField a s = .ok () t ↔ current r ∧ t = s := by
  have eq : s.mem (dataPtr a+8) = byte r.raw 8 := AccountImage.asByte im 8 (by omega)
  simp [receiptField,current,bind_ok_iff,loadU8,rawLoadU8,require_ok_iff,eq]
  grind

theorem progressTest (him : Address.Stored s (keyPtr a) r.raw.account.key)
    (im : BytesAt s (dataPtr j) g.raw.data) (sz : 103 ≤ g.raw.data.length) :
    progressField a j s = .ok () t ↔ (linked g r 10 ∧ current g) ∧ t = s := by
  have lk : AccountImage.KeyAt s (dataPtr j+10) (key g.raw 10) :=
    AccountImage.asKey im 10 (by omega)
  have eq : s.mem (dataPtr j+8) = byte g.raw 8 := AccountImage.asByte im 8 (by omega)
  simp [progressField,linked,current,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,AccountImage.keyEq lk him.bytes.data,
    and_assoc]
  <;> grind

theorem linkTest (domain : Address.Stored s (keyPtr v0) d.raw.account.key)
    (mi : BytesAt s (dataPtr k) m.raw.data) (mw : 83 ≤ m.raw.data.length)
    (ri : BytesAt s (dataPtr a) r.raw.data) (rw : 370 ≤ r.raw.data.length)
    (gi : BytesAt s (dataPtr j) g.raw.data) (gw : 103 ≤ g.raw.data.length) :
    ReceiptFinalAccounts.link v0 k a j s = .ok () t ↔
      ReceiptFinalHistorical.link d m r g ∧ t = s := by
  have lk : AccountImage.KeyAt s (dataPtr a+10) (key r.raw 10) :=
    AccountImage.asKey ri 10 (by omega)
  have eq : s.mem (dataPtr j+94) = byte g.raw 94 := AccountImage.asByte gi 94 (by omega)
  have id : s.readU32 (dataPtr a+42) = s.readU32 (dataPtr k+42) ↔
      field r.raw 42 4 = field m.raw 42 4 :=
    AdlPermitFields.markets (x:=r.raw) (y:=m.raw) 42 ri mi (by omega) mw
  simp [ReceiptFinalAccounts.link,ReceiptFinalHistorical.link,linked,bind_ok_iff,OwnerContext.one,
    requireKeyEq_ok_iff,require_ok_iff,loadU8,rawLoadU8,loadU32,rawLoadU32,
    AccountImage.keyEq lk domain.bytes.data,eq,id,and_assoc]
  <;> grind

theorem receiptSpec (im : Data s q msg b) (w : Width b) (room : 152 ≤ s.stackSp.toNat) :
    Spec s (ReceiptFinalAccounts.receipt q.r q.pid s) 152
      (receiptLookup s q = some b.r.raw.account.key ∧ current b.r) := by
  have parts : ReceiptFinalAccounts.receipt q.r q.pid =
      (receiptKey q >>= fun _ => receiptField q.r) := by
    simp only [ReceiptFinalAccounts.receipt,AdlPermitAccounts.derive,receiptKey,
      MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (receiptAddress (q:=q) im.r.key room) fun _ _ fr =>
    asSpec (fun _ => receiptTest (r:=b.r) (im.later fr).r.bytes w.r)

theorem progressSpec (im : Data s q msg b) (w : Width b) (room : 96 ≤ s.stackSp.toNat) :
    Spec s (ReceiptFinalAccounts.progress q.r q.g q.pid s) 96
      (progressLookup s q = some b.g.raw.account.key ∧ linked b.g b.r 10 ∧ current b.g) := by
  have parts : ReceiptFinalAccounts.progress q.r q.g q.pid =
      (progressKey q >>= fun _ => progressField q.r q.g) := by
    simp only [ReceiptFinalAccounts.progress,AdlPermitAccounts.derive,progressKey,
      MakerAddress.verify,GovernRole.assoc]
    rfl
  rw [parts]
  exact combine (progressAddress (q:=q) im.g.key room) fun _ _ fr =>
    asSpec (fun _ => progressTest (g:=b.g) (r:=b.r) (im.later fr).r.key (im.later fr).g.bytes w.g)

end Program.ReceiptFinalAddress
