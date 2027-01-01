import SweepFeesAddress

namespace Program.SweepFeesVault
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open SweepFeesRule
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open SweepFeesWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame keyAfter)
open GovernCheck (Spec combine asSpec target)
open JournalOpenSpace (Parent)
open OwnerScratch
variable {r owner : Row} {a k l m d : Ptr} {x : Key}
open CashVaultBuffer (args more buf first last)

def keys (q : Slots) : SolanaM Unit := do
  let p ← stackAlloc 128
  storeU64 p 80 0x75615f746c756176
  storeU16 p 88 0x6874
  storeU16 p 90 0
  Owner.seed p 0 (p+80) 10
  Owner.seed p 16 (dataPtr q.d+10) 2
  Owner.seed p 32 (p+90) 2
  Owner.seed p 48 (dataPtr q.d+77) 1
  SweepFees.address q.x q.pid p 4 (p+96)
  Owner.seed p 0 (p+80) 5
  Owner.seed p 48 (keyPtr q.mint) 32
  Owner.seed p 64 (dataPtr q.d+76) 1
  SweepFees.address q.w q.pid p 5 (p+96)

structure Service (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) : Prop where
  signer : target (args s (dataPtr q.d)) (buf s) 4 q.pid 96 = rt.env.derive (signerSeeds b)
  vault : ∀ t, first s q.x q.pid (dataPtr q.d) = .ok () t →
    target (more t (buf s) q.mint (dataPtr q.d)) (buf s) 5 q.pid 96 =
      rt.env.derive (vaultSeeds b)

theorem steps :
    keys q s = .ok () u ↔ ∃ t, first s q.x q.pid (dataPtr q.d) = .ok () t ∧
      last s t q.w q.mint q.pid (dataPtr q.d) = .ok () u := by
  have eq : keys q s =
      (MakerAddress.verify q.x q.pid (buf s) 4 96 >>= fun _ => fun t =>
        MakerAddress.verify q.w q.pid (buf s) 5 96 (more t (buf s) q.mint (dataPtr q.d)))
        (args s (dataPtr q.d)) := rfl
  rw [eq,bind_ok_iff,OwnerContext.one]
  simp only [MakerAddress.accepted]
  rfl

theorem derived (auth : Address.Stored s (keyPtr q.x) b.x.raw.account.key)
    (src : Address.Stored s (keyPtr q.w) b.w.raw.account.key)
    (room : 128 ≤ s.stackSp.toNat) (service : Service s q rt b) :
    Spec s (keys q s) 128 (rt.env.derive (signerSeeds b) = some b.x.raw.account.key ∧
      rt.env.derive (vaultSeeds b) = some b.w.raw.account.key) := by
  obtain ⟨pos,pre,silent⟩ := CashVaultBuffer.init room (dataPtr q.d)
  have fit : (buf s).toNat+(96:Ptr).toNat+32 ≤ s.stackSp.toNat := by
    change (buf s).toNat+96+32 ≤ _;omega
  have firstOk : (∃ t, first s q.x q.pid (dataPtr q.d) = .ok () t) ↔
      rt.env.derive (signerSeeds b) = some b.x.raw.account.key := by
    rw [←service.signer]
    exact Address.check pre 4 q.pid 96 _ _ auth fit
  have middle (t : SvmState) (op : first s q.x q.pid (dataPtr q.d) = .ok () t) :
      Below s (more t (buf s) q.mint (dataPtr q.d)) (buf s) ∧
      traceOf (more t (buf s) q.mint (dataPtr q.d)) = traceOf s := by
    obtain ⟨fr,tr⟩ := GovernInput.kept (p:=q.x) (pid:=q.pid) (n:=4) pre fit silent op
    exact CashVaultBuffer.reuse pos fr tr q.mint (dataPtr q.d)
  have lastOk (t : SvmState) (op : first s q.x q.pid (dataPtr q.d) = .ok () t) :
      (∃ u, last s t q.w q.mint q.pid (dataPtr q.d) = .ok () u) ↔
      rt.env.derive (vaultSeeds b) = some b.w.raw.account.key := by
    rw [←service.vault t op]
    exact Address.check (middle t op).1 5 q.pid 96 _ _ src fit
  constructor
  · constructor
    · rintro ⟨u,h⟩
      obtain ⟨t,op,done⟩ := steps.mp h
      exact ⟨firstOk.mp ⟨t,op⟩,(lastOk t op).mp ⟨u,done⟩⟩
    · rintro ⟨yes,ok⟩
      obtain ⟨t,op⟩ := firstOk.mpr yes
      obtain ⟨u,done⟩ := (lastOk t op).mpr ok
      exact ⟨u,steps.mpr ⟨t,op,done⟩⟩
  · intro u h
    obtain ⟨t,op,done⟩ := steps.mp h
    obtain ⟨mid,q'⟩ := middle t op
    obtain ⟨fr,tr⟩ := GovernInput.kept (p:=q.w) (pid:=q.pid) (n:=5) mid fit q' done
    exact ⟨by rw [fr.sp];exact pos,fr.keep,tr⟩

theorem checked (domain : Parent s q.d b.d) (wide : 82 ≤ b.d.raw.data.length)
    (auth : Address.Stored s (keyPtr q.x) b.x.raw.account.key)
    (src : Address.Stored s (keyPtr q.w) b.w.raw.account.key)
    (room : 128 ≤ s.stackSp.toNat) (service : Service s q rt b) :
    Spec s (SweepFees.vault q.d q.mint q.x q.w q.pid s) 128 (vault rt b) := by
  have link : AccountImage.KeyAt s (dataPtr q.d+44) (key b.d.raw 44) :=
    AccountImage.asKey domain.bytes 44 (by omega)
  unfold SweepFees.vault
  refine GovernCheck.before ?_ (derived auth src room service)
  intro u
  rw [requireKeyEq_ok_iff,AccountImage.keyEq link src.bytes.data]

end Program.SweepFeesVault
