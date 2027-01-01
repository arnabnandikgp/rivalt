import PlacementCrossWalk
import PlacementMarketOrder

namespace Program.PlacementCrossPrepare
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectRows (Book)
open PlacementCrossPrefix (Ready Built Initial)
open PlacementCrossWalk (walk)
open PlaceIndex (Last market count start)
open PlacementMarketMove (Room slot)
open CollectSequence (bind)

variable {b : Book} {s t : SvmState} {target margin record listing : Ptr} {i n : Nat}
    {mid : UInt32}

/-- Evaluate the market search on the original margin, before ordering
has been established. A duplicate still returns its last occurrence. -/
def search (m : Raw) (wanted : Nat) : Nat → Ptr
  | 0 => 16
  | j+1 => if market m j = wanted then UInt64.ofNat j else search m wanted j

theorem last (m : Raw) (wanted : Nat) (cap : n ≤ 16) :
    Last m wanted n (search m wanted n).toNat := by
  induction n with
  | zero => exact .inl ⟨rfl,fun _ lt => by omega⟩
  | succ n ih =>
    rw [search]
    split
    · rename_i eq
      rw [PlaceIndex.hit eq,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    · rename_i ne
      exact (PlaceIndex.miss ne).mpr (ih (by omega))

structure Input (b : Book) (s : SvmState) (margin record listing target : Ptr) (mid : UInt32) :
    Prop where
  key : readPubkey s (record+10) = readPubkey s margin
  cross : s.mem (record+81) = 0
  enabled : s.mem (listing+46) = 1
  marketId : s.readU32 (listing+42) = mid
  selected : Last b.m mid.toNat (count b.m) target.toNat
  room : Room b.p
  init : Initial b target s (count b.m)

def finish (ctx ma target : Ptr) (mid : UInt32) : SolanaM Ptr := do
  let i ← if target == 16 then PlacementInsert.insert ma mid else pure target
  storeU64 ctx 80 i
  loadU64 (PlacementInsert.ptr ma i) 76

def width (s : SvmState) (b : Book) := (s.readU32 (b.p+150)).toUInt64

theorem size (h : Input b s margin record listing target mid) :
    (width s b).toNat = count b.m := by
  rw [width,UInt32.toNat_toUInt64]
  exact read32 h.init.site.margin 150 (by rw [h.init.site.size];decide)

theorem split (h : Input b s margin record listing target mid) :
    PlacementMarkets.prepare b.ctx b.p margin record listing s =
      (walk b.ctx b.p target (width s b) >>= fun _ => finish b.ctx b.p target mid) s := by
  have link : requireKeyEq (record+10) margin 6027 s = .ok () s :=
    (requireKeyEq_ok_iff ..).mpr ⟨h.key,rfl⟩
  have mode : loadU8 record 81 s = .ok 0 s := by rw [← h.cross];rfl
  have ok : loadU8 listing 46 s = .ok 1 s := by rw [← h.enabled];rfl
  have yes : SolanaM.require (((0:UInt8) == 0) && ((1:UInt8) == 1)) 6027 s = .ok () s := rfl
  have amount : loadU32 b.p 150 s = .ok (s.readU32 (b.p+150)) s := rfl
  have bound : (width s b).toNat ≤ 16 := by rw [size h];exact h.init.cap
  have limit : SolanaM.require (width s b ≤ 16) 6027 s = .ok () s :=
    (require_ok_iff ..).mpr ⟨decide_eq_true (UInt64.le_iff_toNat_le.mpr bound),rfl⟩
  have read : loadU32 listing 42 s = .ok mid s := by rw [← h.marketId];rfl
  have op : PlacePosition.find b.p mid.toUInt64 (width s b) s = .ok target s :=
    (PlaceIndex.search h.init.site.margin h.init.site.size bound).mpr
      ⟨by rw [UInt32.toNat_toUInt64,size h];exact h.selected,rfl⟩
  unfold width at limit op
  rw [PlacementMarkets.prepare,bind link,bind mode,bind ok,bind yes,bind amount,bind limit,
    bind read,bind op]
  simp only [walk,GovernRole.assoc]
  rfl

theorem sorted (ready : Ready b target (count b.m))
    (site : CollectSite.Site s b.ctx b.p b.e b.c b.m b.xs []) (cap : count b.m ≤ 16) :
    ∀ j k, j < k → k < count b.m → market b.m j < market b.m k := by
  have same (j : Nat) (lt : j < count b.m) :
      (RiskWire.marketAt b.m j).toNat = market b.m j := by
    rw [← CollectDirectory.index site.margin site.size (i:=j) (by omega)]
    exact read32 site.margin _ (by rw [site.size];omega)
  intro j k jk lt
  induction k with
  | zero => omega
  | succ k ih =>
    have order := (ready (k+1) lt).1
    have cmp : RiskWire.marketAt b.m k < RiskWire.marketAt b.m (k+1) :=
      order.resolve_left (by omega)
    rw [UInt32.lt_iff_toNat_lt,same k (by omega),same _ lt] at cmp
    by_cases eq : j = k
    · exact eq.symm ▸ cmp
    · exact Nat.lt_trans (ih (by omega) (by omega)) cmp

end Program.PlacementCrossPrepare
