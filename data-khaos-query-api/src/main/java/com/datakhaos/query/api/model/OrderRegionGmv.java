package com.datakhaos.query.api.model;

import java.util.List;

public record OrderRegionGmv(String bizDate, String publicationId, String qualitySnapshotId,
                             String publishedAt, boolean truncated, List<RegionAmount> rows) {
    public static final String PATH = "/api/data/v1/order-region-gmv";

    public record RegionAmount(String region, String gmv) {}
}
