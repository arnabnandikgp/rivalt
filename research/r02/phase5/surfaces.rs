use super::*;
use anchor_lang::solana_program::{
    instruction::{AccountMeta, Instruction},
    program::{get_return_data, invoke},
};
use anchor_lang::BorshConfig;
use solana_sha256_hasher::hash;

#[derive(AnchorSerialize, AnchorDeserialize, IdlType, InitSpace, Clone, Copy, Default)]
pub struct SparsePoint {
    pub lots: u64,
    pub bid: u64,
    pub ask: u64,
}

#[derive(AnchorSerialize, AnchorDeserialize, IdlType, InitSpace, Clone, Copy, Default)]
pub struct SurfaceTerms {
    // 0 revokes, 1 exact-size firm quote, 2 batch CPI, 3 scalar CPI.
    pub family: u8,
    pub expires: u64,
    pub cumulative_cap: u64,
    pub points: [SparsePoint; 4],
    pub producer: Address,
    pub program_data: Address,
    pub approved_hash: [u8; 32],
    pub publication: Address,
    pub publication_shape: u64,
}
impl SurfaceTerms {
    pub(crate) fn validate(&self) -> Result<()> {
        require!(self.family <= 3, Fault::MakerBinding);
        if self.family != 0 {
            require!(
                self.cumulative_cap > 0 && self.expires > Clock::get()?.slot,
                Fault::MakerBinding
            );
        }
        if self.family == 1 {
            let mut prior = 0;
            for p in &self.points {
                require!(
                    (p.lots == 0 && p.bid == 0 && p.ask == 0)
                        || (p.lots > prior
                            && p.lots <= self.cumulative_cap
                            && p.bid > 0
                            && p.bid <= p.ask
                            && i128::from(p.ask) <= rivalt_v03_core::MAX_CASH),
                    Fault::MakerBinding
                );
                prior = prior.max(p.lots);
            }
            require!(prior > 0, Fault::MakerBinding);
        }
        Ok(())
    }
}
#[account(borsh)]
#[derive(InitSpace)]
pub struct ResearchSurface {
    pub lane: Address,
    pub generation: u64,
    pub terms: SurfaceTerms,
}

#[derive(Accounts)]
pub struct EnrollSurface {
    #[account(mut)]
    pub owner: Signer,
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"maker",&registration.id.to_le_bytes()],bump=registration.bump,has_one=owner,constraint=registration.active==1 @ Fault::MakerBinding)]
    pub registration: BorshAccount<MakerRegistration>,
    #[account(seeds=[b"maker_cap",&registration.id.to_le_bytes(),&lane.market.to_le_bytes(),&0u16.to_le_bytes()],bump=lane.bump,has_one=registration,constraint=lane.active==1 @ Fault::MakerBinding)]
    pub lane: BorshAccount<MakerLane>,
    #[account(init,payer=owner,space=8+ResearchSurface::INIT_SPACE,seeds=[b"r025",lane.position.as_ref()],bump)]
    pub surface: BorshAccount<ResearchSurface>,
    pub system_program: Program<System>,
}
#[derive(Accounts)]
pub struct UpdateSurface {
    pub owner: Signer,
    pub governance: Signer,
    #[account(seeds=[b"cfg"],bump=protocol.bump,has_one=governance,constraint=protocol.version==VERSION @ Fault::Version)]
    pub protocol: BorshAccount<Protocol>,
    #[account(seeds=[b"maker",&registration.id.to_le_bytes()],bump=registration.bump,has_one=owner)]
    pub registration: BorshAccount<MakerRegistration>,
    #[account(seeds=[b"maker_cap",&registration.id.to_le_bytes(),&lane.market.to_le_bytes(),&0u16.to_le_bytes()],bump=lane.bump,has_one=registration)]
    pub lane: BorshAccount<MakerLane>,
    #[account(mut,seeds=[b"r025",lane.position.as_ref()],bump,has_one=lane)]
    pub surface: BorshAccount<ResearchSurface>,
}

fn word(bytes: &[u8], start: usize) -> u64 {
    u64::from_le_bytes(bytes[start..start + 8].try_into().unwrap())
}

#[inline(never)]
pub(super) fn points(
    a: &mut Accounts,
    c: &ExecuteMarket,
    m: &Nominee,
    intent: &RouteIntent,
    now: Publication,
    menu: &ResearchMenu,
    i: usize,
    sizes: &[u64],
    origin: &mut Option<(u64, u64)>,
) -> Result<Vec<(u64, u64)>> {
    let idx = a.lookup(
        key(&[b"r025", m.lane.position.as_ref()]),
        false,
        Fault::MakerBinding,
    )?;
    let surface: ResearchSurface = a.read(idx)?;
    require!(
        surface.lane == *a.views[m.lane_idx].address() && surface.generation == menu.generations[i],
        Fault::MakerBinding
    );
    let t = surface.terms;
    let active = m.registration.active == 1
        && m.lane.active == 1
        && m.position.closed == 0
        && t.family != 0
        && now.slot <= t.expires;
    let used = if intent.buy {
        m.lane.consumed_ask
    } else {
        m.lane.consumed_bid
    };
    let sized: Vec<_> = sizes
        .iter()
        .copied()
        .filter(|z| active && *z <= t.cumulative_cap.saturating_sub(used))
        .collect();
    let mut out = Vec::new();
    let mut observe = |sequence, shape, publication| {
        *origin = Some((sequence, shape));
        emit!(research::SurfaceRead {
            trader: c.record.financial,
            nonce: intent.nonce,
            maker: m.registration.id,
            family: t.family,
            surface_generation: surface.generation,
            publication,
            sequence,
            shape
        });
    };
    if t.family == 1 {
        observe(
            surface.generation,
            surface.generation,
            *a.views[idx].address(),
        );
        for z in sized {
            if let Some(p) = t.points.iter().find(|p| p.lots == z) {
                out.push((z, if intent.buy { p.ask } else { p.bid }));
            }
        }
        return Ok(out);
    }
    if t.family == 0 {
        return Ok(out);
    }
    let prog = a.lookup(t.producer, false, Fault::MakerBinding)?;
    let data = a.lookup(t.program_data, false, Fault::MakerBinding)?;
    let pubidx = a.lookup(t.publication, false, Fault::MakerBinding)?;
    let (producer, code, publication) = (&a.views[prog], &a.views[data], &a.views[pubidx]);
    let loader = Address::from_str_const("BPFLoaderUpgradeab1e11111111111111111111111");
    require!(
        producer.executable()
            && producer.owner() == &loader
            && !code.executable()
            && code.owner() == &loader
            && !publication.executable()
            && publication.owner() == &t.producer,
        Fault::MakerBinding
    );
    let header = producer.try_borrow()?;
    require!(
        header.len() == 36
            && header[..4] == [2, 0, 0, 0]
            && &header[4..] == t.program_data.as_ref(),
        Fault::MakerBinding
    );
    let bytes = code.try_borrow()?;
    require!(
        (46..=1_048_576).contains(&bytes.len())
            && bytes[..4] == [3, 0, 0, 0]
            && hash(&bytes).to_bytes() == t.approved_hash,
        Fault::MakerUpgrade
    );
    let p = publication.try_borrow()?;
    require!(
        p.len() == 161
            && &p[..8] == b"R02PUB01"
            && &p[8..40] == m.registration.owner.as_ref()
            && &p[129..161] == m.lane.position.as_ref()
            && word(&p, 104) == t.publication_shape,
        Fault::MakerBinding
    );
    let expiry = word(&p, 88)
        .checked_add(word(&p, 96))
        .ok_or(Fault::Arithmetic)?;
    let seq = word(&p, 80);
    observe(seq, t.publication_shape, t.publication);
    let fresh = now.slot >= word(&p, 88) && now.slot <= expiry;
    drop(p);
    drop(bytes);
    drop(header);
    if !fresh || sized.is_empty() {
        return Ok(out);
    }
    let mut signed = Vec::from(&b"R02.5/BestOfMenu"[..]);
    <RouteIntent as SchemaWrite<BorshConfig>>::write(&mut signed, intent)
        .map_err(|_| Fault::SignedOrder)?;
    <ResearchMenu as SchemaWrite<BorshConfig>>::write(&mut signed, menu)
        .map_err(|_| Fault::SignedOrder)?;
    let digest = hash(&signed).to_bytes();
    for chunk in sized.chunks(if t.family == 2 { 32 } else { 1 }) {
        let mut req = Vec::with_capacity(324 + 8 * chunk.len());
        req.extend([1, chunk.len() as u8, u8::from(!intent.buy), 0]);
        for k in [
            ID,
            *c.market.address(),
            m.lane.registration,
            m.lane.position,
            Address::new_from_array(t.approved_hash),
            *c.signer.address(),
            Address::new_from_array(digest),
        ] {
            req.extend(k.as_ref());
        }
        for x in [
            t.publication_shape,
            m.registration.authority_epoch,
            m.lane.depth_epoch,
            surface.generation,
            seq,
            now.slot,
            intent.expiry_slot,
            m.position.core.q as u64,
            m.lane.consumed_bid,
            m.lane.consumed_ask,
            intent.quantity,
            intent.nonce,
        ] {
            req.extend(x.to_le_bytes());
        }
        for z in chunk {
            req.extend(z.to_le_bytes());
        }
        let request_hash = hash(&req).to_bytes();
        invoke(
            &Instruction {
                program_id: t.producer,
                accounts: vec![AccountMeta::new_readonly(t.publication, false)],
                data: req,
            },
            &[publication.to_cpi_handle(), producer.to_cpi_handle()],
        )?;
        let (actual, r) = get_return_data().ok_or(Fault::MakerBinding)?;
        require!(
            actual == t.producer
                && r.len() == 60 + 24 * chunk.len()
                && r[..4] == [1, 0, chunk.len() as u8, 0]
                && r[4..36] == request_hash
                && word(&r, 36) == surface.generation
                && word(&r, 44) == seq
                && word(&r, 52) == expiry,
            Fault::MakerBinding
        );
        for (pt, &z) in r[60..].chunks_exact(24).zip(chunk) {
            let gross = word(pt, 8);
            require!(word(pt, 0) == z && pt[17..] == [0; 7], Fault::MakerBinding);
            match pt[16] {
                0 => {
                    require!(
                        gross >= z.div_ceil(1_000_000)
                            && u128::from(gross) <= u128::from(z) * 1_000_000_000,
                        Fault::MakerBinding
                    );
                    out.push((z, gross));
                }
                1 if gross == 0 => {}
                _ => return Err(Fault::MakerBinding.into()),
            }
        }
    }
    Ok(out)
}
