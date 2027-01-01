import PlacementMarkets
import CollectRows

namespace Program.PlacementCrossSetup
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSearch CollectTable CollectRows CollectSite

/-! Build the lookup site from the actual cross placement context.
The clock input precedes this allocation and lives above the new header. -/
variable {s t : SvmState} {ctx first n pid domain clock : Ptr} {b : Book}

def header (s : SvmState) (ctx domain pid n : Ptr) :=
  let t := ((s.writeU64 ctx pid).writeU64 (ctx+8) domain).writeU64 (ctx+16) 0
  (t.writeU64 (ctx+24) n).writeU64 (ctx+32) 0

structure Head (s : SvmState) (ctx domain pid n : Ptr) : Prop where
  program : s.readU64 ctx = pid
  account : s.readU64 (ctx+8) = domain
  flag : s.readU64 (ctx+16) = 0
  number : s.readU64 (ctx+24) = n
  unused : s.readU64 (ctx+32) = 0

theorem before (s : SvmState) (domain pid n : Ptr) (limit : ctx.toNat+160 ≤ 0x400000000) :
    Head (header s ctx domain pid n) ctx domain pid n ∧
      ∀ j : Ptr, j.toNat < ctx.toNat ∨ ctx.toNat+40 ≤ j.toNat →
        (header s ctx domain pid n).mem j = s.mem j := by
  have a : (ctx+8).toNat = ctx.toNat+8 := u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  have c : (ctx+16).toNat = ctx.toNat+16 := u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have d : (ctx+24).toNat = ctx.toNat+24 := u64_add_ofNat_toNat_noWrap (k:=24) (by omega)
  have e : (ctx+32).toNat = ctx.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  unfold header
  constructor
  · constructor <;>
      (repeat rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]) <;>
      rw [SvmState.readU64_writeU64_same]
  · intro j ex
    repeat rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

def staged (s : SvmState) (ctx domain pid first n clock : Ptr) :=
  let t := header s ctx domain pid n
  let u := t.writeU64 (ctx+40) (t.readU64 clock)
  (u.writeU64 (ctx+72) (u.readU64 (clock+32))).writeU64 (ctx+152) first

theorem initialized (s : SvmState) (ctx domain pid first n clock : Ptr) :
    PlacementMarkets.setup ctx domain pid first n clock s =
      .ok () (staged s ctx domain pid first n clock) := by
  simp only [PlacementMarkets.setup,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,
    loadU64,rawLoadU64,UInt64.add_zero]
  rfl

structure Stored (s t : SvmState) (ctx domain pid first n clock : Ptr) : Prop where
  words : Head t ctx domain pid n
  start : t.readU64 (ctx+152) = first
  height : t.readU64 (ctx+40) = s.readU64 clock
  now : t.readU64 (ctx+72) = s.readU64 (clock+32)
  keep : ∀ j : Ptr, j.toNat < ctx.toNat ∨ ctx.toNat+160 ≤ j.toNat → t.mem j = s.mem j

theorem stored (s : SvmState) (domain pid first n : Ptr)
    (limit : ctx.toNat+160 ≤ 0x400000000)
    (above : ctx.toNat+160 ≤ clock.toNat) (fit : clock.toNat+40 ≤ 2^64) :
    Stored s (staged s ctx domain pid first n clock) ctx domain pid first n clock := by
  let t := header s ctx domain pid n
  let u := t.writeU64 (ctx+40) (t.readU64 clock)
  let v := staged s ctx domain pid first n clock
  have a : (ctx+40).toNat = ctx.toNat+40 := u64_add_ofNat_toNat_noWrap (k:=40) (by omega)
  have c : (ctx+72).toNat = ctx.toNat+72 := u64_add_ofNat_toNat_noWrap (k:=72) (by omega)
  have d : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  have e : (clock+32).toNat = clock.toNat+32 := u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  obtain ⟨h,keep⟩ := before s domain pid n limit
  have height : t.readU64 clock = s.readU64 clock :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j lo _ => keep j (by omega))
  have now : u.readU64 (clock+32) = s.readU64 (clock+32) := by
    refine MemBytes.readU64_of_mem_eq (by omega) (fun j lo _ => ?_)
    exact (MemBytes.writeU64_mem_outside t (ctx+40) j (t.readU64 clock) (by omega) (by omega)).trans
      (keep j (by omega))
  have unchanged (j : Ptr) (ex : j.toNat < ctx.toNat+40 ∨ ctx.toNat+160 ≤ j.toNat) :
      v.mem j = t.mem j := by
    unfold v staged
    repeat rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
  have old (off : Ptr) (small : off.toNat ≤ 32) :
      v.readU64 (ctx+off) = t.readU64 (ctx+off) := by
    have pos : (ctx+off).toNat = ctx.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j _ hi => unchanged j (.inl (by omega)))
  have id : v.readU64 ctx = t.readU64 ctx := by simpa using old 0 (by decide)
  refine ⟨⟨id.trans h.program,(old 8 (by decide)).trans h.account,(old 16 (by decide)).trans h.flag,
    (old 24 (by decide)).trans h.number,(old 32 (by decide)).trans h.unused⟩,
    SvmState.readU64_writeU64_same ..,?_,?_,fun j ex =>
    (unchanged j (by omega)).trans (keep j (by omega))⟩
  · unfold staged
    repeat rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
    rw [SvmState.readU64_writeU64_same]
    exact height
  · unfold staged
    rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      SvmState.readU64_writeU64_same]
    exact now

structure Inputs (s : SvmState) (b : Book) (domain pid first n clock : Ptr) : Prop where
  id : Address.Stored (input s) pid b.e.runtime.clearing
  domainKey : Address.Stored (input s) (AccountView.keyPtr domain) b.c.domain.key
  time : ObserveTime.Values s clock b.e.clock
  margin : BytesAt s b.p b.m.data
  size : b.m.data.length = 1698
  above : 0x400000000 ≤ b.p.toNat
  table : Table s first b.xs
  number : n.toNat = b.xs.length
  cap : b.xs.length ≤ 64
  distinct : (b.xs.map (·.account.key)).Nodup
  low : s.stackSp.toNat ≤ b.ctx.toNat
  high : b.ctx.toNat+256 ≤ 0x400000000
  earlier : b.ctx.toNat+256 ≤ clock.toNat
  clockFits : clock.toNat+40 ≤ 2^64

theorem run (h : Inputs s b domain pid first n clock) :
    ∃ t, PlacementMarkets.setup b.ctx domain pid first n clock s = .ok () t ∧
      Site t b.ctx b.p b.e b.c b.m b.xs [] ∧ t.readU64 (b.ctx+16) = 0 ∧
      t.stackSp = s.stackSp ∧ traceOf t = traceOf s ∧
      ∀ j : Ptr, j.toNat < b.ctx.toNat ∨ b.ctx.toNat+160 ≤ j.toNat → t.mem j = s.mem j := by
  let t := staged s b.ctx domain pid first n clock
  have hi := h.high
  have src := stored s domain pid first n (ctx:=b.ctx) (clock:=clock)
    (by omega) (by have := h.earlier;omega) h.clockFits
  have unchangedAbove : Stable s t := fun j ge => src.keep j (.inr (by omega))
  have site : Site t b.ctx b.p b.e b.c b.m b.xs [] := by
    refine ⟨⟨h.low,by omega,?_,?_,h.cap,h.distinct,?_,by simp⟩,?_,?_,⟨?_,?_⟩,
      FundEvent.move h.margin (fun j ge _ => unchangedAbove j (Nat.le_trans h.above ge)),h.size,h.above⟩
    · rw [src.start];exact unchanged unchangedAbove h.table
    · rw [src.words.number];exact h.number
    · rw [src.words.unused];exact CollectTracked.empty b.xs
    · rw [src.words.program];exact CollectProgress.held unchangedAbove h.id
    · rw [src.words.account];exact CollectProgress.held unchangedAbove h.domainKey
    · rw [src.height];exact h.time.slot
    · rw [UInt64.add_assoc,show (40:Ptr)+32 = 72 by rfl,src.now];exact h.time.now
  exact ⟨t,initialized ..,site,src.words.flag,rfl,rfl,src.keep⟩

end Program.PlacementCrossSetup
