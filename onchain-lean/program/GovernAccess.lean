import GovernFive

namespace Program.GovernAccess
variable {full : LeanSVM.Ptr}
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents
open OwnerAdmission (Meta storedAfter metaAfter)
open GovernInput
open GovernRoute GovernGate
open OwnerPair (message program)
open GovernCheck

def seeds (d a : Raw) : List Bytes :=
  [[114,111,108,101],field d 10 2,field a 74 4,[byte a 78],field a 42 32]

def Active (e : Env) (d a : Raw) : Prop :=
  GovernContract.Record e a (seeds d a) 88 [46,219,197,24,233,249,253,154] ∧
    key a 10 = d.account.key ∧ a.account.writable = true

theorem parts (dom acc pid : Ptr) :
    GovernRole.context dom acc pid =
    (GovernMarket.head dom acc pid 88 0x9afdf9e918c5db2e >>= fun _ =>
      GovernLookup.roleKey dom acc pid) := by
  simp only [GovernMarket.head,GovernRole.assoc]
  rfl

structure Linked (s : SvmState) (i : Ptr) (xs : List SerializedAccSpec) (full : Ptr)
    (e : Env) (g p d a : Raw) (ix : Bytes) : Prop where
  serialized : ValidSerializedInput s i xs full
  wide : 16 ≤ full
  count : xs.length = 4
  length : ix.length = 16
  tag : ix.take 8 = [36,223,162,98,168,209,75,151]
  input : BytesAt s (message i xs) ix
  above : s.stackSp.toNat ≤ (message i xs).toNat
  authority : GovernRoot.Linked s (accPtr i xs 0) (accPtr i xs 1) (accPtr i xs 2)
    (program i xs full) e g p d
  account : Image s (accPtr i xs 3) a
  size : a.data.length = 88
  role : ∀ t, root i xs full s = .ok () t → Derives e a (seeds d a)
    (GovernLookup.roleResult t (accPtr i xs 2) (accPtr i xs 3) (program i xs full))
  room : 336 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0
  now : s.unixTimestamp.toBitVec.toInt = e.clock.time

abbrev check (i : Ptr) (xs : List SerializedAccSpec) (full : Ptr) :=
  GovernRole.context (accPtr i xs 2) (accPtr i xs 3) (program i xs full)

def admit (i : Ptr) (xs : List SerializedAccSpec) (full : Ptr) : SolanaM Unit := do
  root i xs full
  check i xs full

theorem checked {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d a : Raw} {ix : Bytes} {t : SvmState}
    (link : Linked s i xs full e g p d a ix) (ok : root i xs full s = .ok () t) :
    Spec t (check i xs full t) 136 (Active e d a) := by
  have f := (GovernRoot.authority link.authority).frame _ ok
  have im := after link.account f
  have h := GovernMarket.checked 6004 (e := e) (n := 88) (tag := 0x9afdf9e918c5db2e)
    im (keyAfter link.authority.id f) (keyAfter link.authority.domainImage.info.address f)
    link.size (by rw [link.size];decide)
  have room := link.room
  have := f.level
  have addr := GovernLookup.role (domainRaw := d) im (by omega) (link.role t ok)
  rw [check,parts]
  apply GovernCheck.change (GovernCheck.before h addr)
  simp only [Active,GovernContract.Record,Header,seeds]
  constructor
  · rintro ⟨⟨⟨pr,ex,sz,tag,ver⟩,w,k⟩,adr⟩
    exact ⟨⟨pr,ex,sz,tag,ver,adr⟩,k,w⟩
  · rintro ⟨⟨pr,ex,sz,tag,ver,adr⟩,k,w⟩
    exact ⟨⟨⟨pr,ex,sz,tag,ver⟩,w,k⟩,adr⟩

theorem decision {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d a : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d a ix) :
    Spec s (admit i xs full s) 296 (GovernContract.Root e g p d ∧ Active e d a) :=
  combine (f := root i xs full) (g := check i xs full) (GovernRoot.authority link.authority)
    (fun _ h _ => checked link h)

theorem route {s : SvmState} {i : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {g p d a : Raw} {ix : Bytes}
    (link : Linked s i xs full e g p d a ix) :
    Govern.entry i s =
      match admit i xs full s with
      | .err code t => .err code t
      | .ok _ t => GovernRole.change (data i xs 3) (message i xs) t := by
  have tag : s.readU64 (message i xs) = 0x974bd1a862a2df24 :=
    (AccountImage.tagEq link.input (by rw [link.length];decide) _).mpr link.tag
  rw [roleEntry link.serialized link.wide link.count tag]
  simp only [admit,GovernRole.splitRole,Bind.bind,SolanaM.bind,check]
  cases root i xs full s with
  | err => rfl
  | ok _ t =>
    simp only
    cases GovernRole.context (accPtr i xs 2) (accPtr i xs 3) (program i xs full) t <;> rfl

end Program.GovernAccess
