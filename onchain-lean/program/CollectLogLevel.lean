import CollectEmit

namespace Program.CollectLogLevel
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents EventBuffer FundBuffer CollectLog

def Stable {α : Type} (op : SolanaM α) :=
  ∀ s x t, op s = .ok x t → t.stackSp = s.stackSp

theorem bind {α β : Type} {op : SolanaM α} {k : α → SolanaM β}
    (a : Stable op) (b : ∀ x, Stable (k x)) : Stable (op >>= k) := by
  intro s y t ok
  obtain ⟨x,u,h,f⟩ := (bind_ok_iff ..).mp ok
  exact (b _ _ _ _ f).trans (a _ _ _ h)

theorem loop (dst src len : Ptr) (n : Nat) (s : SvmState) :
    (sysMemcpy.loop dst src len n s).stackSp = s.stackSp := by
  induction n generalizing s with
  | zero => rfl
  | succ n ih => rw [sysMemcpy.loop,ih];rfl

theorem copy (p q k : Ptr) : Stable (memcpy p q k) := by
  intro s y t ok
  unfold memcpy sysMemcpy at ok
  split at ok
  · contradiction
  split at ok
  · cases ok;rfl
  · cases ok;apply loop

theorem body (b ctx slot pool row atoms : Ptr) : Stable (emit b ctx slot pool row atoms) := by
  unfold emit
  simp only [GovernRole.assoc]
  refine bind (copy _ _ _) ?_
  intro _
  refine bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine bind (copy _ _ _) ?_
  intro _
  refine bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine bind (by intro s x t h;cases h;rfl) ?_
  intro _
  refine bind (copy _ _ _) ?_
  intro _
  refine bind (copy _ _ _) ?_
  intro _
  refine bind (copy _ _ _) ?_
  intro _
  refine bind (copy _ _ _) ?_
  intro _
  refine bind (copy _ _ _) ?_
  intro _
  refine bind (copy _ _ _) ?_
  intro _
  intro s x t h
  cases h
  rfl

theorem headerDepth {s t : SvmState} {b : Ptr} (ok : header 264 245 tag s = .ok b t) :
    t.stackSp = s.stackSp-264 := by
  simp only [header,Owner.seed,Bind.bind,SolanaM.bind,stackAlloc,rawStackAlloc,
    storeU64,rawStoreU64,storeU8,rawStoreU8,Pure.pure,SolanaM.pure] at ok
  cases ok
  rfl

theorem depth {s t : SvmState} {ctx slot pool row atoms : Ptr}
    (ok : Collect.collectionEvent ctx slot pool row atoms s = .ok () t) :
    t.stackSp = s.stackSp-264 := by
  rw [parts,bind_ok_iff] at ok
  obtain ⟨b,u,first,last⟩ := ok
  exact (body _ _ _ _ _ _ _ _ _ last).trans (headerDepth first)

end Program.CollectLogLevel
