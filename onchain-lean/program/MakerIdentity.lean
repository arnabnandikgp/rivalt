import MakerLookup
import GovernRole

namespace Program.MakerIdentity
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid n tag buf off : Ptr} {used : Nat} {k : Key}

open MakerLookup

def version (acc : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 (data acc) 8) == 1) 6001

def link (book acc : Ptr) : SolanaM Unit :=
  requireKeyEq (data acc+10) (name book) 2001

theorem bookParts :
    MakerPublish.book book pid = (do
      MakerPublish.record book pid 619 0xde553e5b23792279
      bookKey book pid
      version book : SolanaM Unit) := by
  simp only [bookKey,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem priceParts :
    MakerPublish.price acc book pid = (do
      MakerPublish.record acc pid 82 0x4b2724533d7f6b32
      priceKey book acc pid
      link book acc
      version acc : SolanaM Unit) := by
  simp only [priceKey,MakerAddress.verify,GovernRole.assoc]
  rfl

theorem supported (h : MakerHeader.Image s acc a) (room : 9 ≤ a.data.length) (t : SvmState) :
    version acc s = .ok () t ↔ byte a 8 = 1 ∧ t = s := by
  have read : s.mem (data acc+8) = byte a 8 := AccountImage.asByte h.bytes 8 room
  simp [version,bind_ok_iff,require_ok_iff,read]
  exact fun _ => eq_comm

theorem linked (h : MakerHeader.Image s acc a) (ref : Address.Stored s (name book) k)
    (room : 42 ≤ a.data.length) (t : SvmState) :
    link book acc s = .ok () t ↔ key a 10 = k ∧ t = s := by
  have fk : AccountImage.KeyAt s (data acc+10) (key a 10) := AccountImage.asKey h.bytes 10 room
  rw [link,requireKeyEq_ok_iff,AccountImage.keyEq fk ref.bytes.data]

theorem recordQuiet (acc pid n tag : Ptr) : BankTrace.Silent (MakerPublish.record acc pid n tag) := by
  unfold MakerPublish.record
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

theorem silent (book acc pid : Ptr) :
    BankTrace.Silent (MakerPublish.book book pid) ∧ BankTrace.Silent (MakerPublish.price acc book pid) := by
  have ver (r : Ptr) : BankTrace.Silent (version r) := by
    unfold version
    apply BankTrace.bind (fun _ => rfl)
    exact fun _ => BankTrace.require _ _
  rw [bookParts,priceParts]
  exact ⟨BankTrace.bind (recordQuiet _ _ _ _) (fun _ => BankTrace.bind (bookSilent _ _) (fun _ => ver _)),
    BankTrace.bind (recordQuiet _ _ _ _) (fun _ => BankTrace.bind (priceSilent _ _ _) (fun _ =>
      BankTrace.bind (BankTrace.key _ _ _) (fun _ => ver _)))⟩

end Program.MakerIdentity
